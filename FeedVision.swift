import SwiftUI
import PhotosUI
import AVFoundation
import UIKit
import ImageIO

struct PreviewProfile: Codable, Equatable {
    var username = "snk0ne"
    var displayName = "SNKØNE"
    var bio = "Streetwear & sneakers\nSi no es seguro, no es SNKØNE."
    var avatar: String? = nil
}

enum FeedRange: String, CaseIterable, Identifiable {
    case current = "Actual", week = "7 días", month = "30 días", all = "Todo"
    var id: String { rawValue }
}

enum FeedFilter: String, CaseIterable, Identifiable {
    case grid = "Perfil", reels = "Reels", photos = "Fotos"
    var id: String { rawValue }
}

struct FeedVision: View {
    @EnvironmentObject private var s: Store
    @State private var range: FeedRange = .month
    @State private var filter: FeedFilter = .grid
    @State private var editProfile = false
    @State private var active: Piece?
    @State private var editPiece: Piece?
    @State private var swapSource: UUID?
    @State private var pendingSwap: [UUID] = []
    @State private var confirmation = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)
    private var profile: PreviewProfile { s.data.profile ?? PreviewProfile() }
    private var visible: [Piece] {
        let cutoff: Date? = range == .week ? Calendar.current.date(byAdding: .day, value: 7, to: Date()) : range == .month ? Calendar.current.date(byAdding: .day, value: 30, to: Date()) : nil
        return s.data.pieces.filter { p in
            guard ["Foto", "Reel", "Carrusel"].contains(p.kind) else { return false }
            if filter == .grid && p.kind == "Reel" && p.showOnGrid == false { return false }
            if filter == .reels && p.kind != "Reel" { return false }
            if filter == .photos && p.kind == "Reel" { return false }
            if p.state == "Publicado manualmente" { return true }
            guard range != .current, p.state == "Planificado", let date = p.date else { return false }
            return cutoff.map { date <= $0 } ?? true
        }.sorted { a,b in
            if filter == .grid && (a.pinnedOnGrid == true) != (b.pinnedOnGrid == true) { return a.pinnedOnGrid == true }
            if (a.date ?? .distantPast) != (b.date ?? .distantPast) { return (a.date ?? .distantPast) > (b.date ?? .distantPast) }
            return a.id.uuidString < b.id.uuidString
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Text("SIMULACIÓN LOCAL · INSTAGRAM").font(.caption2.monospaced()).foregroundStyle(.secondary)
                Picker("Horizonte", selection: $range) { ForEach(FeedRange.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                header
                Picker("Contenido", selection: $filter) { ForEach(FeedFilter.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Text(swapSource == nil ? "Mantén pulsada una pieza planificada y arrástrala sobre otra para intercambiar horarios. También puedes usar el menú de cada pieza." : "Selecciona otra pieza planificada para intercambiar horarios.")
                    .font(.caption).foregroundStyle(.secondary)
                if swapSource != nil { Button("Cancelar intercambio") { swapSource = nil }.font(.caption) }
                if visible.isEmpty {
                    ContentUnavailableView("Tu perfil está vacío", systemImage: "square.grid.3x3", description: Text("Importa contenido al Vault y planifícalo. Para recrear tu perfil actual, importa las piezas ya publicadas y márcalas como publicadas manualmente."))
                } else {
                    LazyVGrid(columns: columns, spacing: 2) { ForEach(visible) { piece in tile(piece) } }
                }
                Text("Las publicaciones fijadas aparecen primero en Perfil. No se consultan seguidores, estadísticas ni publicaciones reales de Instagram. El recorte es aproximado.").font(.caption).foregroundStyle(.secondary)
            }.padding()
        }
        .navigationTitle("Feed Vision")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { editProfile = true } label: { Image(systemName: "person.crop.circle.badge.pencil") }.accessibilityLabel("Editar perfil simulado") } }
        .sheet(isPresented: $editProfile) { ProfileEditor(profile: profile) }
        .sheet(item: $active) { piece in NavigationStack { PostPreview(piece: piece, profile: profile).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Cerrar") { active = nil } } } } }
        .sheet(item: $editPiece) { Editor(p: $0) }
        .confirmationDialog("¿Intercambiar fechas de publicación?", isPresented: $confirmation, titleVisibility: .visible) {
            Button("Intercambiar horarios") { applySwap() }
            Button("Cancelar", role: .cancel) { pendingSwap = []; swapSource = nil }
        } message: { Text("Se modificarán las fechas del calendario local. No se harán cambios en Instagram.") }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("@" + profile.username).font(.title2.bold())
            HStack(spacing: 18) {
                MediaThumb(file: profile.avatar, video: false, symbol: "person.crop.circle", aspect: 1).frame(width: 76).clipShape(Circle())
                VStack { Text("\(visible.count)").font(.title3.bold()); Text("En esta vista").font(.caption2) }.frame(maxWidth: .infinity)
                VStack { Text("\(visible.filter{$0.state == "Planificado"}.count)").font(.title3.bold()); Text("Planificados").font(.caption2) }.frame(maxWidth: .infinity)
            }
            Text(profile.displayName).font(.subheadline.bold())
            Text(profile.bio).font(.subheadline)
            Button("Editar perfil simulado") { editProfile = true }.buttonStyle(.bordered).frame(maxWidth: .infinity)
        }
    }
    @ViewBuilder private func tile(_ p: Piece) -> some View {
        let canMove = p.state == "Planificado" && p.date != nil
        Button {
            if let source = swapSource { requestSwap(source, p.id) } else { active = p }
        } label: {
            MediaThumb(file: p.cover ?? p.media, video: p.cover == nil && p.kind == "Reel", symbol: p.kind == "Reel" ? "film" : "photo", aspect: filter == .reels ? 9/16 : 3/4)
                .overlay(alignment: .topTrailing) { if p.kind != "Foto" || p.pinnedOnGrid == true { Image(systemName: p.pinnedOnGrid == true ? "pin.fill" : p.kind == "Reel" ? "play.rectangle.fill" : "square.on.square").font(.caption).padding(6).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 5)).padding(5) } }
                .overlay(alignment: .bottomLeading) { if p.state == "Planificado" { Text(p.date?.formatted(.dateTime.day().month().hour().minute()) ?? "Plan").font(.system(size: 9,weight: .medium)).lineLimit(1).padding(4).background(.black.opacity(0.75)).padding(3) } }
                .overlay { if swapSource == p.id { Rectangle().strokeBorder(.white, lineWidth: 3) } }
        }.buttonStyle(.plain)
        .accessibilityLabel(p.title + ", " + p.state)
        .contextMenu {
            Button("Editar", systemImage: "pencil") { editPiece = p }
            if canMove { Button("Intercambiar horario", systemImage: "arrow.left.arrow.right") { swapSource = p.id } }
            Button(p.pinnedOnGrid == true ? "Desfijar" : "Fijar en simulación", systemImage: "pin") { var updated = p; updated.pinnedOnGrid = !(p.pinnedOnGrid ?? false); s.put(updated) }
            if p.kind == "Reel" { Button(p.showOnGrid == false ? "Mostrar en perfil" : "Ocultar del perfil", systemImage: "square.grid.3x3") { var updated = p; updated.showOnGrid = p.showOnGrid == false; s.put(updated) } }
        }
        .draggable(canMove ? p.id.uuidString : "")
        .dropDestination(for: String.self) { items, _ in
            guard canMove, let first = items.first, let source = UUID(uuidString: first) else { return false }
            return requestSwap(source, p.id)
        }
    }
    @discardableResult private func requestSwap(_ a: UUID, _ b: UUID) -> Bool {
        guard a != b, let first = s.data.pieces.first(where: {$0.id == a}), let second = s.data.pieces.first(where: {$0.id == b}), first.state == "Planificado", second.state == "Planificado", first.date != nil, second.date != nil else { swapSource = nil; return false }
        pendingSwap = [a,b]; confirmation = true; return true
    }
    private func applySwap() {
        defer { pendingSwap = []; swapSource = nil }
        guard pendingSwap.count == 2, let a = s.data.pieces.firstIndex(where: {$0.id == pendingSwap[0]}), let b = s.data.pieces.firstIndex(where: {$0.id == pendingSwap[1]}), s.data.pieces[a].state == "Planificado", s.data.pieces[b].state == "Planificado" else { return }
        var library = s.data
        let first = library.pieces[a].date; library.pieces[a].date = library.pieces[b].date; library.pieces[b].date = first
        s.data = library
    }
}

struct MediaThumb: View {
    @EnvironmentObject private var s: Store
    let file: String?
    let video: Bool
    let symbol: String
    let aspect: CGFloat
    @State private var image: UIImage?
    var body: some View {
        Color(uiColor: .secondarySystemBackground).aspectRatio(aspect, contentMode: .fit)
            .overlay { GeometryReader { proxy in
                if let image { Image(uiImage: image).resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped() }
                else { Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).frame(maxWidth: .infinity,maxHeight: .infinity) }
            }}.clipped()
            .task(id: "\(file ?? "")-\(video)") {
                image = nil
                guard let file else { return }
                let url = s.mediaDir.appendingPathComponent(file)
                if video {
                    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url)); generator.appliesPreferredTrackTransform = true; generator.maximumSize = CGSize(width: 512,height: 512)
                    if let result = try? await generator.image(at: .zero), !Task.isCancelled { image = UIImage(cgImage: result.image) }
                } else {
                    let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:768,kCGImageSourceCreateThumbnailWithTransform:true]
                    if let source = CGImageSourceCreateWithURL(url as CFURL,nil), let cg = CGImageSourceCreateThumbnailAtIndex(source,0,opts as CFDictionary), !Task.isCancelled { image = UIImage(cgImage:cg) }
                }
            }
    }
}

struct ProfileEditor: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    @State var profile: PreviewProfile
    @State private var item: PhotosPickerItem?
    @State private var loading = false
    var body: some View {
        NavigationStack { Form {
            Section("Identidad del perfil") {
                MediaThumb(file:profile.avatar,video:false,symbol:"person.crop.circle",aspect:1).frame(width:80).clipShape(Circle())
                PhotosPicker("Elegir foto de perfil",selection:$item,matching:.images).disabled(loading)
                TextField("Usuario",text:$profile.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Nombre",text:$profile.displayName)
                TextEditor(text:$profile.bio).frame(minHeight:80)
            }
            Section { Text("Estos datos solo se utilizan en la simulación. No modifican tu cuenta real.").font(.caption) }
        }.navigationTitle("Perfil simulado").toolbar {
            ToolbarItem(placement:.cancellationAction){Button("Cancelar"){dismiss()}}
            ToolbarItem(placement:.confirmationAction){Button("Guardar"){s.data.profile=profile;dismiss()}.disabled(loading)}
        }.onChange(of:item){_,v in guard let v else{return};loading=true;Task{defer{loading=false};do{if let bytes=try await v.loadTransferable(type:Data.self),let im=UIImage(data:bytes){let name="avatar-\(UUID().uuidString).jpg";let thumb=UIGraphicsImageRenderer(size:CGSize(width:256,height:256)).image{_ in im.draw(in:CGRect(x:0,y:0,width:256,height:256))};if let data=thumb.jpegData(compressionQuality:0.85){try data.write(to:s.mediaDir.appendingPathComponent(name),options:.atomic);profile.avatar=name}}}catch{s.message=error.localizedDescription}}} }
    }
}

struct CoverPicker: View {
    @EnvironmentObject private var s: Store
    @Binding var piece: Piece
    @State private var item: PhotosPickerItem?
    @State private var loading = false
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            MediaThumb(file:piece.cover ?? piece.media,video:piece.cover == nil,symbol:"film",aspect:3/4).frame(width:100)
            PhotosPicker("Elegir portada del Reel",selection:$item,matching:.images).disabled(loading)
            if piece.cover != nil { Button("Usar fotograma del video") { piece.cover=nil } }
            if loading { ProgressView() }
        }.onChange(of:item){_,v in guard let v else{return};loading=true;Task{defer{loading=false};do{if let bytes=try await v.loadTransferable(type:Data.self),let im=UIImage(data:bytes),let data=im.jpegData(compressionQuality:0.85){let name="cover-\(UUID().uuidString).jpg";try data.write(to:s.mediaDir.appendingPathComponent(name),options:.atomic);piece.cover=name}}catch{s.message=error.localizedDescription}}}
    }
}

struct PostPreview: View {
    let piece: Piece
    let profile: PreviewProfile
    var body: some View {
        ScrollView { VStack(alignment:.leading,spacing:12) {
            Text("VISTA PREVIA · NO PUBLICADO DESDE STUDIO").font(.caption2.monospaced()).foregroundStyle(.secondary)
            HStack { MediaThumb(file:profile.avatar,video:false,symbol:"person.crop.circle",aspect:1).frame(width:36).clipShape(Circle());Text(profile.username).font(.subheadline.bold());Spacer();Image(systemName:"ellipsis") }
            MediaThumb(file:piece.cover ?? piece.media,video:piece.cover == nil && piece.kind == "Reel",symbol:piece.kind == "Reel" ? "film" : "photo",aspect:piece.kind == "Reel" ? 9/16 : 4/5)
            HStack(spacing:17){Image(systemName:"heart");Image(systemName:"bubble.right");Image(systemName:"paperplane");Spacer();Image(systemName:"bookmark")}.font(.title2)
            Text(profile.username).font(.subheadline.bold()) + Text("  " + (piece.ig.isEmpty ? "Sin descripción todavía" : piece.ig)).font(.subheadline)
            if !piece.hashtags.isEmpty { Text(piece.hashtags).foregroundStyle(.blue).font(.subheadline) }
            if let date=piece.date { Text("Fecha local: " + date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary) }
            Text(piece.kind == "Reel" ? "Vista de portada, no reproducción del video." : piece.kind == "Carrusel" ? "Vista de una imagen; carrusel multiarchivo pendiente." : "Recorte simulado.").font(.caption).foregroundStyle(.secondary)
        }.padding() }.navigationTitle("Vista previa").navigationBarTitleDisplayMode(.inline)
    }
}
