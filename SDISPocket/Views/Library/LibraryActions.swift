//
//  LibraryActions.swift
//  SDIS Pocket
//
//  Menu « + » (importer, scanner, nouveau dossier) et présentation
//  des écrans associés, réutilisés par la bibliothèque et les dossiers.
//

import SwiftUI
import SwiftData
import VisionKit

/// Destination de navigation : un document ouvert à une page précise.
struct ReaderRoute: Hashable {
    let document: LibraryDocument
    let page: Int
}

struct LibraryAddMenu: View {
    let center: LibraryActionCenter

    var body: some View {
        Menu {
            Button {
                center.showImporter = true
            } label: {
                Label("Importer des fichiers", systemImage: "folder.badge.plus")
            }
            Button {
                if VNDocumentCameraViewController.isSupported {
                    center.showScanner = true
                } else {
                    center.scanNotSupported = true
                }
            } label: {
                Label("Scanner un document", systemImage: "doc.viewfinder")
            }
            Divider()
            Button {
                center.showNewFolder = true
            } label: {
                Label("Nouveau dossier", systemImage: "folder.fill.badge.plus")
            }
            Button {
                center.showCategories = true
            } label: {
                Label("Gérer les catégories", systemImage: "tag")
            }
        } label: {
            Image(systemName: "plus")
                .fontWeight(.semibold)
        }
        .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
    }
}

struct LibraryActionsModifier: ViewModifier {
    @Bindable var center: LibraryActionCenter
    let folder: Folder?

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var pendingScan: [UIImage] = []
    @State private var showScanTitle = false
    @State private var scanTitle = ""

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $center.showImporter,
                          allowedContentTypes: DocumentImporter.supportedTypes,
                          allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    let report = DocumentImporter.importFiles(urls, into: folder, context: context)
                    router.show(report.message, symbol: report.failures.isEmpty ? "tray.and.arrow.down.fill" : "exclamationmark.triangle.fill")
                    if report.failures.isEmpty { Haptics.success() } else { Haptics.warning() }
                case .failure(let error):
                    router.show(error.localizedDescription, symbol: "xmark.octagon.fill")
                    Haptics.error()
                }
            }
            .fullScreenCover(isPresented: $center.showScanner, onDismiss: {
                if !pendingScan.isEmpty {
                    scanTitle = DocumentImporter.defaultScanTitle()
                    showScanTitle = true
                }
            }) {
                DocumentScannerView { images in
                    pendingScan = images
                    center.showScanner = false
                } onCancel: {
                    center.showScanner = false
                }
                .ignoresSafeArea()
            }
            .alert("Nom du document scanné", isPresented: $showScanTitle) {
                TextField("Titre", text: $scanTitle)
                Button("Enregistrer") {
                    let images = pendingScan
                    pendingScan = []
                    if DocumentImporter.importScan(images: images, title: scanTitle, into: folder, context: context) != nil {
                        router.show("Document scanné enregistré", symbol: "doc.viewfinder.fill")
                        Haptics.success()
                    } else {
                        router.show("Échec de l'enregistrement du scan", symbol: "xmark.octagon.fill")
                        Haptics.error()
                    }
                }
                Button("Annuler", role: .cancel) { pendingScan = [] }
            } message: {
                Text("\(pendingScan.count) page(s). Le texte sera reconnu automatiquement sur l'iPhone.")
            }
            .alert("Scanner indisponible", isPresented: $center.scanNotSupported) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Le scanner nécessite l'appareil photo d'un iPhone réel (il ne fonctionne pas dans le simulateur).")
            }
            .sheet(isPresented: $center.showNewFolder) {
                FolderEditorView(folder: nil, parent: folder)
            }
            .sheet(isPresented: $center.showCategories) {
                CategoryManagerView()
            }
    }
}

extension View {
    func libraryActions(_ center: LibraryActionCenter, folder: Folder?) -> some View {
        modifier(LibraryActionsModifier(center: center, folder: folder))
    }
}

// MARK: - Scanner VisionKit

struct DocumentScannerView: UIViewControllerRepresentable {
    var onFinish: ([UIImage]) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScannerView

        init(parent: DocumentScannerView) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            var images: [UIImage] = []
            for index in 0..<scan.pageCount {
                images.append(scan.imageOfPage(at: index))
            }
            parent.onFinish(images)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}

// MARK: - Ligne de document avec actions (favori, infos, révisions, partage, suppression)

struct LibraryDocumentRow: View {
    let document: LibraryDocument
    var showFolder: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var showInfo = false
    @State private var showGenerate = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationLink(value: document) {
            DocumentRow(document: document, showFolder: showFolder)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                toggleFavorite()
            } label: {
                Label(document.isFavorite ? "Retirer" : "Favori", systemImage: document.isFavorite ? "star.slash.fill" : "star.fill")
            }
            .tint(.yellow)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                confirmDelete = true
            } label: {
                Label("Supprimer", systemImage: "trash.fill")
            }
            .tint(.red)
            Button {
                showInfo = true
            } label: {
                Label("Infos", systemImage: "info.circle.fill")
            }
            .tint(Theme.night)
        }
        .contextMenu {
            Button {
                toggleFavorite()
            } label: {
                Label(document.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris",
                      systemImage: document.isFavorite ? "star.slash" : "star")
            }
            Button {
                showInfo = true
            } label: {
                Label("Infos, dossier et catégorie", systemImage: "info.circle")
            }
            Button {
                showGenerate = true
            } label: {
                Label("Générer des révisions", systemImage: "wand.and.stars")
            }
            ShareLink(item: document.fileURL) {
                Label("Partager le fichier", systemImage: "square.and.arrow.up")
            }
            Divider()
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Label("Supprimer", systemImage: "trash")
            }
        }
        .sheet(isPresented: $showInfo) {
            DocumentInfoView(document: document)
        }
        .sheet(isPresented: $showGenerate) {
            GenerateRevisionView(document: document)
        }
        .confirmationDialog("Supprimer « \(document.title) » ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer définitivement", role: .destructive) {
                DocumentImporter.delete(document, context: context)
                Haptics.warning()
            }
        } message: {
            Text("Le fichier et ses annotations seront supprimés de cet iPhone. Les paquets de révision associés sont conservés.")
        }
    }

    private func toggleFavorite() {
        document.isFavorite.toggle()
        try? context.save()
        Haptics.success()
        router.show(document.isFavorite ? "Ajouté aux favoris" : "Retiré des favoris",
                    symbol: document.isFavorite ? "star.fill" : "star.slash")
    }
}

// MARK: - Ligne de dossier

struct FolderRow: View {
    let folder: Folder

    var body: some View {
        HStack(spacing: 14) {
            IconBadge(symbol: folder.symbol, color: Color(hex: folder.colorHex), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                let subCount = folder.children?.count ?? 0
                Text(subCount > 0
                     ? "\(folder.totalDocumentCount) doc. · \(subCount) sous-dossier(s)"
                     : "\(folder.totalDocumentCount) document(s)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
