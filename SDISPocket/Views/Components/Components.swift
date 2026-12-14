//
//  Components.swift
//  SDIS Pocket
//
//  Composants réutilisables.
//

import SwiftUI
import PDFKit

// MARK: - En-tête de section

struct SectionHeader: View {
    let title: String
    var symbol: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(Theme.red)
            }
            Text(title)
                .font(.title3.weight(.bold))
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle) {
                    Haptics.tap()
                    action()
                }
                .font(.subheadline.weight(.semibold))
                .tint(Theme.red)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Pastille d'icône

struct IconBadge: View {
    let symbol: String
    var color: Color = Theme.red
    var size: CGFloat = 42

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(color.gradient)
            )
    }
}

// MARK: - Tuile statistique

struct StatTile: View {
    let value: String
    let label: String
    let symbol: String
    var color: Color = Theme.red

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(color)
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCardBackground(cornerRadius: 20)
    }
}

// MARK: - Anneau de progression

struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 8
    var color: Color = Theme.red

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.8), value: progress)
        }
    }
}

// MARK: - Pastille de catégorie

struct CategoryChip: View {
    let name: String
    let symbol: String
    let colorHex: String
    var isSelected: Bool = false

    var body: some View {
        Label(name, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(isSelected ? .white : Color(hex: colorHex))
            .background(
                Capsule().fill(isSelected ? AnyShapeStyle(Color(hex: colorHex).gradient) : AnyShapeStyle(Color(hex: colorHex).opacity(0.14)))
            )
    }
}

// MARK: - Miniature de document (première page du PDF)

final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(for key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func store(_ image: UIImage, for key: String) { cache.setObject(image, forKey: key as NSString) }
    func clear() { cache.removeAllObjects() }
}

struct DocumentThumbnail: View {
    let document: LibraryDocument
    var width: CGFloat = 46
    @State private var image: UIImage?

    var body: some View {
        let height = width * 1.32
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Theme.nightGradient
                Image(systemName: document.kindSymbol)
                    .font(.system(size: width * 0.4))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        .task(id: document.storedFileName) { await load(height: height) }
    }

    private func load(height: CGFloat) async {
        let key = document.storedFileName
        if let cached = ThumbnailCache.shared.image(for: key) {
            image = cached
            return
        }
        let url = document.fileURL
        let ext = document.fileExtension
        let size = CGSize(width: width * 3, height: height * 3)
        let rendered: UIImage? = await Task.detached(priority: .utility) { () -> UIImage? in
            if ext == "pdf" {
                guard let pdf = PDFDocument(url: url), let page = pdf.page(at: 0) else { return nil }
                return page.thumbnail(of: size, for: .mediaBox)
            }
            if TextExtractor.imageExtensions.contains(ext), let full = UIImage(contentsOfFile: url.path) {
                return full.preparingThumbnail(of: size)
            }
            return nil
        }.value
        if let rendered {
            ThumbnailCache.shared.store(rendered, for: key)
            withAnimation(.easeOut(duration: 0.2)) { image = rendered }
        }
    }
}

// MARK: - Ligne de document

struct DocumentRow: View {
    let document: LibraryDocument
    var showFolder: Bool = false

    var body: some View {
        HStack(spacing: 14) {
            DocumentThumbnail(document: document)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(document.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(2)
                    if document.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                    }
                }
                HStack(spacing: 6) {
                    if document.status != .inForce {
                        CategoryChip(name: document.status.label, symbol: document.status.symbol,
                                     colorHex: document.status.colorHex)
                    }
                    if let category = document.category {
                        CategoryChip(name: category.name, symbol: category.symbol, colorHex: category.colorHex)
                    }
                    Text(detailLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if showFolder, let folder = document.folder {
                    Label(folder.path, systemImage: "folder")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if document.indexing == .pending {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var detailLine: String {
        var parts: [String] = []
        if !document.reference.isEmpty { parts.append(document.reference) }
        if !document.version.isEmpty { parts.append(document.version) }
        if document.pageCount > 0 { parts.append("\(document.pageCount) p.") }
        parts.append(document.fileExtension.uppercased())
        parts.append(document.formattedSize)
        return parts.joined(separator: " · ")
    }
}

// MARK: - Notification éphémère (toast)

struct ToastView: View {
    let toast: Toast

    var body: some View {
        Label(toast.message, systemImage: toast.symbol)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: Capsule())
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Bandeau d'avertissement (traçabilité)

struct DisclaimerBanner: View {
    var text: String = "Seuls les documents officiels de votre SDIS font foi. Vérifiez toujours la source avant toute application opérationnelle."

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundStyle(Theme.red)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.red.opacity(0.08)))
    }
}

// MARK: - Sélecteur de couleur et d'icône

struct ColorSymbolPicker: View {
    @Binding var colorHex: String
    @Binding var symbol: String
    var symbols: [String] = Theme.folderSymbols

    var body: some View {
        Section("Couleur") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                ForEach(Theme.palette, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex).gradient)
                        .frame(width: 30, height: 30)
                        .overlay(Circle().stroke(.primary, lineWidth: colorHex == hex ? 2.5 : 0).padding(-3))
                        .onTapGesture {
                            Haptics.selection()
                            colorHex = hex
                        }
                }
            }
            .padding(.vertical, 6)
        }
        Section("Icône") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 14) {
                ForEach(symbols, id: \.self) { item in
                    Image(systemName: item)
                        .font(.title3)
                        .frame(width: 40, height: 40)
                        .foregroundStyle(symbol == item ? .white : Color(hex: colorHex))
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(symbol == item ? Color(hex: colorHex) : Color(hex: colorHex).opacity(0.12))
                        )
                        .onTapGesture {
                            Haptics.selection()
                            symbol = item
                        }
                }
            }
            .padding(.vertical, 6)
        }
    }
}
