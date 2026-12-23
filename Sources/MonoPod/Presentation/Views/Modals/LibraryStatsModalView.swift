import SwiftUI

public struct LibraryStatsModalView: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    private var isPortuguese: Bool {
        appState.loc.language == .portuguese
    }

    private var musicTracks: [iPodTrack] {
        (appState.detector.selectedDevice?.library?.tracks ?? []).filter { !$0.isVideo && !$0.isPodcast && !$0.isAudiobook }
    }

    private var totalDurationFormatted: String {
        let totalSeconds = musicTracks.reduce(0) { $0 + ($1.durationMs / 1000) }
        let hours = totalSeconds / 3600
        let mins = (totalSeconds % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(mins)m"
        }
        return "\(mins) min"
    }

    private var totalBytes: Int64 {
        musicTracks.reduce(Int64(0)) { $0 + Int64($1.fileSize) }
    }

    private var totalPlays: Int {
        musicTracks.reduce(0) { $0 + $1.playCount }
    }

    private var codecBreakdown: [(codec: String, count: Int, bytes: Int64, color: Color)] {
        var counts: [String: (Int, Int64)] = [:]
        for track in musicTracks {
            let fmt = track.fileFormat.lowercased()
            let label: String
            switch fmt {
            case "alac": label = "ALAC (Lossless)"
            case "m4a", "aac", "m4b": label = track.bitrate > 500 ? "ALAC / M4A" : "AAC (M4A)"
            case "mp3": label = "MP3"
            case "wav", "aiff", "aif": label = "PCM (WAV/AIFF)"
            default: label = fmt.uppercased()
            }
            let current = counts[label] ?? (0, 0)
            counts[label] = (current.0 + 1, current.1 + Int64(track.fileSize))
        }
        let palette: [String: Color] = [
            "ALAC (Lossless)": .green,
            "ALAC / M4A": .mint,
            "AAC (M4A)": .blue,
            "MP3": .orange,
            "PCM (WAV/AIFF)": .purple
        ]
        return counts
            .map { (codec: $0.key, count: $0.value.0, bytes: $0.value.1, color: palette[$0.key] ?? .secondary) }
            .sorted { $0.bytes > $1.bytes }
    }

    private var topArtists: [(name: String, plays: Int, tracks: Int)] {
        var byArtist: [String: (plays: Int, tracks: Int)] = [:]
        for track in musicTracks {
            let artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !artist.isEmpty else { continue }
            let cur = byArtist[artist] ?? (0, 0)
            byArtist[artist] = (cur.plays + track.playCount, cur.tracks + 1)
        }
        let sorted = byArtist.map { (name: $0.key, plays: $0.value.plays, tracks: $0.value.tracks) }
        if totalPlays > 0 {
            return Array(sorted.sorted { $0.plays > $1.plays || ($0.plays == $1.plays && $0.tracks > $1.tracks) }.prefix(5))
        }
        return Array(sorted.sorted { $0.tracks > $1.tracks }.prefix(5))
    }

    private var topTracks: [iPodTrack] {
        let played = musicTracks.filter { $0.playCount > 0 }.sorted { $0.playCount > $1.playCount }
        return Array(played.prefix(5))
    }

    private var estimatedAAC256SavingsBytes: Int64 {
        var savings: Int64 = 0
        for track in musicTracks where track.bitrate > 320 && track.durationMs > 0 {
            let estimatedAACBytes = Int64(Double(track.durationMs) / 1000.0 * 32_000.0)
            let diff = Int64(track.fileSize) - estimatedAACBytes
            if diff > 0 { savings += diff }
        }
        return savings
    }

    public var body: some View {
        MonoPodSheet(
            title: isPortuguese ? "Estatísticas & iPod Wrapped" : "Library Stats & iPod Wrapped",
            subtitle: isPortuguese
                ? "Resumo da sua biblioteca, codecs, artistas mais ouvidos e economia de espaço"
                : "Overview of your library, codecs, top artists, and potential storage savings",
            systemImage: "chart.bar.xaxis",
            size: .large,
            scrolls: true
        ) {
            VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
                // Hero KPI cards
                HStack(spacing: 12) {
                    statCard(
                        icon: "music.note",
                        color: MonoPodTheme.accentColor,
                        value: "\(musicTracks.count)",
                        label: isPortuguese ? "Músicas" : "Songs"
                    )
                    statCard(
                        icon: "clock.fill",
                        color: .blue,
                        value: totalDurationFormatted,
                        label: isPortuguese ? "Duração Total" : "Total Time"
                    )
                    statCard(
                        icon: "internaldrive.fill",
                        color: .purple,
                        value: ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file),
                        label: isPortuguese ? "Espaço em Áudio" : "Audio Size"
                    )
                    statCard(
                        icon: "play.circle.fill",
                        color: .green,
                        value: "\(totalPlays)",
                        label: isPortuguese ? "Reproduções" : "Total Plays"
                    )
                }

                // Codec breakdown
                MonoPodSection(isPortuguese ? "Distribuição de Formatos & Codecs" : "Codec & Format Distribution") {
                    VStack(spacing: 10) {
                        ForEach(codecBreakdown, id: \.codec) { item in
                            let ratio = totalBytes > 0 ? Double(item.bytes) / Double(totalBytes) : 0
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Circle().fill(item.color).frame(width: 8, height: 8)
                                    Text(item.codec)
                                        .font(.system(size: 12, weight: .semibold))
                                    Spacer()
                                    Text("\(item.count) • \(ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)) (\(Int((ratio * 100).rounded()))%)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.primary.opacity(0.08))
                                        Capsule().fill(item.color).frame(width: max(4, geo.size.width * ratio))
                                    }
                                }
                                .frame(height: 6)
                            }
                        }

                        if estimatedAAC256SavingsBytes > 50_000_000 {
                            Divider().opacity(0.4)
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(.orange)
                                Text(isPortuguese
                                     ? "Economia estimada convertendo Lossless/Hi-Res para AAC 256 kbps: ~\(ByteCountFormatter.string(fromByteCount: estimatedAAC256SavingsBytes, countStyle: .file))"
                                     : "Estimated space savings converting Lossless/Hi-Res to AAC 256 kbps: ~\(ByteCountFormatter.string(fromByteCount: estimatedAAC256SavingsBytes, countStyle: .file))")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(14)
                }

                // Top Artists
                if !topArtists.isEmpty {
                    MonoPodSection(totalPlays > 0
                        ? (isPortuguese ? "Top Artistas (Mais Ouvidos)" : "Top Artists (Most Played)")
                        : (isPortuguese ? "Top Artistas (Mais Faixas na Biblioteca)" : "Top Artists (Most Tracks in Library)")
                    ) {
                        VStack(spacing: 0) {
                            ForEach(Array(topArtists.enumerated()), id: \.element.name) { idx, artist in
                                if idx > 0 { MonoPodRowDivider(inset: 42) }
                                HStack(spacing: 12) {
                                    Text("#\(idx + 1)")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(idx == 0 ? .yellow : (idx == 1 ? .secondary : (idx == 2 ? .orange : .secondary)))
                                        .frame(width: 24, alignment: .trailing)

                                    Text(artist.name)
                                        .font(.system(size: 13, weight: .medium))
                                        .lineLimit(1)

                                    Spacer()

                                    Text(totalPlays > 0
                                         ? (isPortuguese ? "\(artist.plays) plays • \(artist.tracks) faixas" : "\(artist.plays) plays • \(artist.tracks) tracks")
                                         : (isPortuguese ? "\(artist.tracks) faixas" : "\(artist.tracks) tracks"))
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                            }
                        }
                    }
                }

                // Top Tracks by Play Count
                if !topTracks.isEmpty {
                    MonoPodSection(isPortuguese ? "Músicas Mais Ouvidas" : "Most Played Songs") {
                        VStack(spacing: 0) {
                            ForEach(Array(topTracks.enumerated()), id: \.element.id) { idx, track in
                                if idx > 0 { MonoPodRowDivider(inset: 42) }
                                HStack(spacing: 12) {
                                    Text("#\(idx + 1)")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(MonoPodTheme.accentColor)
                                        .frame(width: 24, alignment: .trailing)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(track.title)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        Text(track.artist)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Text("\(track.playCount)x")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(MonoPodTheme.accentColor)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                            }
                        }
                    }
                }
            }
        } footer: {
            Spacer()
            Button(isPortuguese ? "Fechar" : "Done") {
                appState.isLibraryStatsModalPresented = false
            }
            .buttonStyle(LiquidGlassButton(isProminent: true))
            .keyboardShortcut(.defaultAction)
        }
    }

    @ViewBuilder
    private func statCard(icon: String, color: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)

            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
    }
}
