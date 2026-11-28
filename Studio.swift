import SwiftUI
import PhotosUI
import AVFoundation
import UIKit
import UniformTypeIdentifiers
import LocalAuthentication
import Security

struct Piece: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = "Nueva idea"
    var kind = "Reel"
    var notes = ""
    var media: String? = nil
    var tags = ""
    var ig = ""
    var fb = ""
    var hashtags = ""
    var hook = ""
    var keywords = ""
    var cta = ""
    var pinned = ""
    var state = "Idea"
    var date: Date? = nil
    var views = 0
    var visits = 0
    var sales = 0
    var cover: String? = nil
    var showOnGrid: Bool? = nil
    var pinnedOnGrid: Bool? = nil
}
struct Library: Codable {
    var pieces: [Piece] = []
    var brand = "SNKØNE. Streetwear y sneakers. Español de México; inglés breve opcional. Estilo premium, natural y minimalista. No inventar precios, autenticidad, disponibilidad ni promesas. Si no es seguro, no es SNKØNE."
    var references = ""
    var endpoint = ""
    var faceID = false
    var profile: PreviewProfile? = nil
}
struct AIResult: Codable {
    let ig, fb, hashtags, hook, keywords, cta, pinned: String
}
struct AIRequest: Codable {
    let brand, references, title, kind, notes: String
    let images: [String]
    let previous: [String]
}
enum StudioError: LocalizedError {
    case invalidURL, server(Int), noFrames
    var errorDescription: String? {
        switch self { case .invalidURL: return "Configura una URL HTTPS de tu servidor."; case .server(let n): return "El servidor respondió HTTP \(n)."; case .noFrames: return "No se pudieron extraer fotogramas." }
    }
}
@MainActor final class Store: ObservableObject {
    @Published var data = Library() { didSet { save() } }
    @Published var message = ""
    @Published var busy = false
    let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SNKONEStudio", isDirectory: true)
    var mediaDir: URL { root.appendingPathComponent("Media", isDirectory: true) }
    var file: URL { root.appendingPathComponent("library.json") }
    init() {
        do { try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) { data = try JSONDecoder().decode(Library.self, from: Data(contentsOf: file)) }
        } catch { message = "No se pudo abrir la biblioteca: \(error.localizedDescription)" }
    }
    func save() { do { try JSONEncoder().encode(data).write(to: file, options: .atomic) } catch { message = "No se pudo guardar: \(error.localizedDescription)" } }
    func put(_ p: Piece) { if let i = data.pieces.firstIndex(where: {$0.id == p.id}) { data.pieces[i] = p } else { data.pieces.append(p) } }
    func importItems(_ items: [PhotosPickerItem]) async {
        busy = true; defer { busy = false }
        for item in items {
            do {
                guard let bytes = try await item.loadTransferable(type: Data.self) else { continue }
                let type = item.supportedContentTypes.first(where: {$0.conforms(to: .movie) || $0.conforms(to: .image)})
                let video = type?.conforms(to: .movie) == true
                let name = UUID().uuidString + "." + (type?.preferredFilenameExtension ?? (video ? "mov" : "jpg"))
                try bytes.write(to: mediaDir.appendingPathComponent(name), options: .atomic)
                var p = Piece(); p.title = video ? "Reel importado" : "Foto importada"; p.kind = video ? "Reel" : "Foto"; p.media = name; put(p)
            } catch { message = "Importación: \(error.localizedDescription)" }
        }
    }
    func token() -> String {
        let q: [String: Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"SNKONEStudio",kSecAttrAccount as String:"server",kSecReturnData as String:true]
        var r: CFTypeRef?; guard SecItemCopyMatching(q as CFDictionary,&r) == errSecSuccess, let b = r as? Data else { return "" }; return String(data:b,encoding:.utf8) ?? ""
    }
    func setToken(_ token: String) {
        let q: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"SNKONEStudio",kSecAttrAccount as String:"server"]
        SecItemDelete(q as CFDictionary); var a = q; a[kSecValueData as String] = Data(token.utf8); a[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        if !token.isEmpty && SecItemAdd(a as CFDictionary,nil) != errSecSuccess { message = "No se pudo guardar el token." }
    }
    func images(_ p: Piece) async throws -> [String] {
        guard let f = p.media else { return [] }; let url = mediaDir.appendingPathComponent(f)
        func encode(_ image: UIImage) -> String? {
            let ratio = min(1, 768 / max(image.size.width,image.size.height)); let size = CGSize(width:image.size.width*ratio,height:image.size.height*ratio)
            let r = UIGraphicsImageRenderer(size:size).image { _ in image.draw(in:CGRect(origin:.zero,size:size)) }
            return r.jpegData(compressionQuality:0.75)?.base64EncodedString()
        }
        if p.kind != "Reel" { return UIImage(contentsOfFile:url.path).flatMap(encode).map{[$0]} ?? [] }
        let asset = AVURLAsset(url:url); let duration = try await asset.load(.duration).seconds
        guard duration.isFinite && duration > 0 else { throw StudioError.noFrames }
        let gen = AVAssetImageGenerator(asset:asset); gen.appliesPreferredTrackTransform = true; gen.maximumSize = CGSize(width:768,height:768)
        var result: [String] = []
        for fraction in [0.1,0.35,0.6,0.85] { if let cg = try? gen.copyCGImage(at:CMTime(seconds:duration*fraction,preferredTimescale:600),actualTime:nil), let b = encode(UIImage(cgImage:cg)) { result.append(b) } }
        if result.isEmpty { throw StudioError.noFrames }; return result
    }
    func generate(_ p: Piece) async throws -> Piece {
        guard let base = URL(string:data.endpoint), base.scheme == "https", base.host != nil else { throw StudioError.invalidURL }
        let input = AIRequest(brand:data.brand,references:data.references,title:p.title,kind:p.kind,notes:p.notes,images:try await images(p),previous:Array(data.pieces.filter{$0.id != p.id && !$0.ig.isEmpty}.suffix(10).map{String($0.ig.prefix(800))}))
        var request = URLRequest(url:base.appendingPathComponent("generate")); request.httpMethod = "POST"; request.timeoutInterval = 120; request.setValue("application/json",forHTTPHeaderField:"Content-Type"); request.setValue("Bearer \(token())",forHTTPHeaderField:"Authorization"); request.httpBody = try JSONEncoder().encode(input)
        let (body,response) = try await URLSession.shared.data(for:request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw StudioError.server((response as? HTTPURLResponse)?.statusCode ?? 0) }
        let r = try JSONDecoder().decode(AIResult.self,from:body); var out = p; out.ig = r.ig; out.fb = r.fb; out.hashtags = r.hashtags; out.hook = r.hook; out.keywords = r.keywords; out.cta = r.cta; out.pinned = r.pinned; if out.state == "Idea" { out.state = "Borrador" }; return out
    }
    func batch(_ ids: [UUID]) async { busy = true; defer { busy = false }; for id in ids { guard let p = data.pieces.first(where:{$0.id == id}) else {continue}; do { put(try await generate(p)) } catch { message = "\(p.title): \(error.localizedDescription)"; break } } }
    func autoPlan(_ ids: [UUID], start: Date, photos: Int, reels: Int) {
        let cal = Calendar.current
        let day = max(cal.startOfDay(for:start), cal.startOfDay(for:Date()))
        let selected = Set(ids)
        let others = data.pieces.filter{ !selected.contains($0.id) && ($0.state == "Planificado" || $0.state == "Publicado manualmente") }
        var used = Set(others.compactMap(\.date))
        var daily: [Date: [String: Int]] = [:]
        for p in others { if let date = p.date { daily[cal.startOfDay(for:date),default:[:]][p.kind == "Reel" ? "Reel" : "Foto",default:0] += 1 } }
        var library = data
        for id in ids {
            guard let index = library.pieces.firstIndex(where:{$0.id == id}), library.pieces[index].state != "Publicado manualmente" else {continue}
            let type = library.pieces[index].kind == "Reel" ? "Reel" : "Foto"
            let cap = max(1,type == "Reel" ? reels : photos)
            var found: Date?
            for offset in 0..<3660 {
                guard let d = cal.date(byAdding:.day,value:offset,to:day) else {continue}
                if daily[d,default:[:]][type,default:0] >= cap {continue}
                for slot in 0..<cap {
                    let minute = 480 + slot*720/cap + (type == "Reel" ? 0 : 7)
                    guard let date = cal.date(byAdding:.minute,value:minute,to:d), date > Date(), !used.contains(date) else {continue}
                    found = date; break
                }
                if found != nil {break}
            }
            guard let date = found else {message="No se encontró espacio para todas las piezas.";break}
            used.insert(date);daily[cal.startOfDay(for:date),default:[:]][type,default:0] += 1
            library.pieces[index].date=date;library.pieces[index].state="Planificado"
        }
        data = library
    }
}
@main struct StudioApp: App { @StateObject var store = Store(); var body: some Scene { WindowGroup { Root().environmentObject(store).preferredColorScheme(.dark) } } }
struct Root: View {
    @EnvironmentObject var s: Store; @Environment(\.scenePhase) var phase; @State var unlocked = false
    var body: some View { Group { if s.data.faceID && !unlocked { VStack(spacing:20) { Image(systemName:"faceid").font(.system(size:50)); Text("SNKØNE Studio").font(.title.bold()); Button("Desbloquear",action:unlock) } } else { TabView { Home().tabItem{Label("Inicio",systemImage:"house")}; Vault().tabItem{Label("Vault",systemImage:"archivebox")}; Planner().tabItem{Label("Calendario",systemImage:"calendar")}; Stats().tabItem{Label("Análisis",systemImage:"chart.bar.xaxis")}; Settings().tabItem{Label("Marca",systemImage:"slider.horizontal.3")} }.tint(.white) } }.onChange(of:phase){ _,v in if v == .background {unlocked = false} }.alert("SNKØNE Studio",isPresented:Binding(get:{!s.message.isEmpty},set:{if !$0{s.message=""}})){ Button("OK"){s.message=""} } message:{Text(s.message)} }
    func unlock(){ let c = LAContext(); var e:NSError?; guard c.canEvaluatePolicy(.deviceOwnerAuthentication,error:&e) else {s.message="Autenticación no disponible.";return}; c.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Acceder a Studio"){ok,_ in Task{@MainActor in unlocked=ok} } }
}
struct Home: View { @EnvironmentObject var s:Store; var body:some View { NavigationStack { ScrollView { VStack(alignment:.leading,spacing:16){ Text("SNKØNE").font(.system(size:43,weight:.black)); Text("STUDIO / CONTENT CONTROL").font(.caption.monospaced()).foregroundStyle(.secondary); HStack{metric("Ideas",s.data.pieces.filter{$0.state=="Idea"}.count);metric("Borradores",s.data.pieces.filter{$0.state=="Borrador"}.count);metric("Planificados",s.data.pieces.filter{$0.state=="Planificado"}.count)}; NavigationLink { FeedVision() } label: { HStack { Image(systemName:"square.grid.3x3"); VStack(alignment:.leading){Text("Feed Vision").font(.headline);Text("Previsualiza y organiza tu perfil").font(.caption).foregroundStyle(.secondary)}; Spacer(); Image(systemName:"chevron.right") }.padding(14).background(.thinMaterial,in:RoundedRectangle(cornerRadius:14)) }.buttonStyle(.plain); Text("Objetivo diario").font(.headline); HStack{metric("Fotos",5);metric("Reels",15)}; Text("Próximas piezas").font(.headline); ForEach(s.data.pieces.filter{$0.date != nil && $0.state=="Planificado"}.sorted{($0.date ?? .distantFuture)<($1.date ?? .distantFuture)}.prefix(8)){p in HStack{Text(p.title);Spacer();Text(p.date!,format:.dateTime.day().month().hour().minute()).font(.caption)}}; Text("Planificación local. La publicación real se confirma manualmente.").font(.footnote).foregroundStyle(.secondary) }.padding() }.navigationTitle("Inicio").navigationBarTitleDisplayMode(.inline) } }; func metric(_ label:String,_ n:Int)->some View{ VStack(alignment:.leading){Text("\(n)").font(.title.bold());Text(label).font(.caption).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,alignment:.leading).padding(12).background(.thinMaterial,in:RoundedRectangle(cornerRadius:14)) } }
struct Vault: View { @EnvironmentObject var s:Store; @State var items:[PhotosPickerItem]=[]; @State var query=""; @State var selected=Set<UUID>(); @State var selectionMode=false; @State var editing:Piece?; var filtered:[Piece]{s.data.pieces.filter{query.isEmpty || ($0.title+" "+$0.tags+" "+$0.notes).localizedCaseInsensitiveContains(query)}}
    var body:some View{ NavigationStack{ List{ if s.busy{ProgressView("Procesando…")}; ForEach(filtered){p in Button{if selectionMode{if selected.contains(p.id){selected.remove(p.id)}else{selected.insert(p.id)}}else{editing=p}}label:{HStack{Image(systemName:selectionMode ? (selected.contains(p.id) ? "checkmark.circle.fill":"circle"):(p.kind=="Reel" ? "film":"photo")); VStack(alignment:.leading){Text(p.title);Text("\(p.kind) · \(p.state)").font(.caption).foregroundStyle(.secondary)}; Spacer(); if p.media != nil{Image(systemName:"paperclip").foregroundStyle(.secondary)}}}.buttonStyle(.plain) }; if selectionMode{Button("Generar con IA (\(selected.count))"){let ids=filtered.filter{selected.contains($0.id)}.map(\.id);Task{await s.batch(ids)}}.disabled(selected.isEmpty || s.busy)} }.searchable(text:$query).navigationTitle("Vault").toolbar{ToolbarItem(placement:.topBarLeading){Button(selectionMode ? "Listo":"Seleccionar"){selectionMode.toggle();selected=[]}}; ToolbarItemGroup(placement:.topBarTrailing){PhotosPicker(selection:$items,maxSelectionCount:100,matching:.any(of:[.images,.videos])){Image(systemName:"photo.on.rectangle.angled")}.disabled(s.busy);Button{editing=Piece()}label:{Image(systemName:"plus")}}}.onChange(of:items){_,value in guard !value.isEmpty else{return};Task{await s.importItems(value);items=[]}}.sheet(item:$editing){p in Editor(p:p)} } }
}
struct Editor: View { @EnvironmentObject var s:Store; @Environment(\.dismiss) var dismiss; @State var p:Piece; @State var loading=false; @State var planned=false
    var body:some View { NavigationStack{ Form{ Section("Contenido"){TextField("Título",text:$p.title);Picker("Formato",selection:$p.kind){ForEach(["Reel","Foto","Carrusel","Historia","Referencia"],id:\.self){Text($0)}};TextField("Etiquetas",text:$p.tags);TextEditor(text:$p.notes).frame(minHeight:85);if let f=p.media{if p.kind != "Reel",let im=UIImage(contentsOfFile:s.mediaDir.appendingPathComponent(f).path){Image(uiImage:im).resizable().scaledToFit().frame(maxHeight:180)};Text(f).font(.caption)}};Section("Vista previa"){NavigationLink { PostPreview(piece:p, profile:s.data.profile ?? PreviewProfile()) } label:{Label("Ver publicación",systemImage:"eye")}; if p.kind == "Reel" { Toggle("Mostrar en cuadrícula del perfil",isOn:Binding(get:{p.showOnGrid ?? true},set:{p.showOnGrid=$0})); CoverPicker(piece:$p) }; Toggle("Fijar en perfil simulado",isOn:Binding(get:{p.pinnedOnGrid ?? false},set:{p.pinnedOnGrid=$0})) };Section("Inteligencia artificial"){Button{loading=true;Task{defer{loading=false};do{p=try await s.generate(p);s.put(p)}catch{s.message=error.localizedDescription}}}label:{if loading{ProgressView()}else{Label("Generar descripciones",systemImage:"sparkles")}}.disabled(loading);field("Instagram",$p.ig);field("Facebook",$p.fb);field("Hashtags",$p.hashtags);field("Hook",$p.hook);field("SEO",$p.keywords);field("CTA",$p.cta);field("Comentario fijado",$p.pinned);ShareLink(item:p.ig+"\n\n"+p.hashtags){Label("Compartir texto Instagram",systemImage:"square.and.arrow.up")};Button("Copiar texto Instagram"){UIPasteboard.general.string=p.ig+"\n\n"+p.hashtags} }; Section("Calendario"){Picker("Estado manual",selection:$p.state){ForEach(["Idea","Borrador","Planificado","Publicado manualmente","Fallido"],id:\.self){Text($0)}};Toggle("Fecha planificada",isOn:$planned).onChange(of:planned){_,v in p.date=v ? (p.date ?? Date()):nil};if planned{DatePicker("Fecha",selection:Binding(get:{p.date ?? Date()},set:{p.date=$0}))}};Section("Resultados manuales"){TextField("Visualizaciones",value:$p.views,format:.number).keyboardType(.numberPad);TextField("Visitas",value:$p.visits,format:.number).keyboardType(.numberPad);TextField("Ventas atribuidas",value:$p.sales,format:.number).keyboardType(.numberPad)} }.navigationTitle("Publicación").toolbar{ToolbarItem(placement:.cancellationAction){Button("Cerrar"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("Guardar"){s.put(p);dismiss()}.disabled(loading)}}.onAppear{planned=p.date != nil} } }; func field(_ title:String,_ text:Binding<String>)->some View{ VStack(alignment:.leading){Text(title).font(.caption).foregroundStyle(.secondary);TextEditor(text:text).frame(minHeight:65)} } }
struct Planner: View { @EnvironmentObject var s:Store; @State var start=Date();@State var photos=5;@State var reels=15;@State var confirm=false; var pending:[Piece]{s.data.pieces.filter{$0.date==nil && ($0.kind=="Foto" || $0.kind=="Reel") && $0.state != "Publicado manualmente"}};var body:some View{NavigationStack{List{Section{NavigationLink { FeedVision() } label:{Label("Feed Vision · Planificador visual",systemImage:"square.grid.3x3")}};Section("Distribución automática local"){DatePicker("Desde",selection:$start,displayedComponents:.date);Stepper("Fotos / día: \(photos)",value:$photos,in:1...20);Stepper("Reels / día: \(reels)",value:$reels,in:1...25);Button("Distribuir \(pending.count) piezas"){confirm=true}.disabled(pending.isEmpty);Text("Usa franjas de 08:00 a 20:00. No envía contenido a Meta.").font(.caption).foregroundStyle(.secondary)};Section("Agenda"){ForEach(s.data.pieces.filter{$0.date != nil}.sorted{($0.date ?? .distantFuture)<($1.date ?? .distantFuture)}){p in VStack(alignment:.leading){Text(p.title);Text(p.date!,format:.dateTime.weekday().day().month().hour().minute());Text(p.state).font(.caption).foregroundStyle(.secondary)}}}}.navigationTitle("Calendario").confirmationDialog("¿Distribuir las piezas sin fecha?",isPresented:$confirm){Button("Planificar localmente"){s.autoPlan(pending.map(\.id),start:start,photos:photos,reels:reels)}}}} }
struct Stats:View{@EnvironmentObject var s:Store;var body:some View{NavigationStack{List{Section("Datos registrados manualmente"){LabeledContent("Visualizaciones",value:"\(s.data.pieces.reduce(0){$0+$1.views})");LabeledContent("Visitas",value:"\(s.data.pieces.reduce(0){$0+$1.visits})");LabeledContent("Ventas atribuidas",value:"\(s.data.pieces.reduce(0){$0+$1.sales})")};Section("Contenido con mayor alcance"){ForEach(s.data.pieces.sorted{$0.views>$1.views}.prefix(20)){p in LabeledContent(p.title,value:"\(p.views)")}}}.navigationTitle("Análisis")}}}
struct Settings:View{@EnvironmentObject var s:Store;@State var token="";var body:some View{NavigationStack{Form{Section("Brand Intelligence"){TextEditor(text:$s.data.brand).frame(minHeight:130);Text("Referencias de descripciones y estilo").font(.caption);TextEditor(text:$s.data.references).frame(minHeight:180)};Section("Conexión IA"){TextField("https://tu-servidor",text:$s.data.endpoint).textInputAutocapitalization(.never).autocorrectionDisabled();SecureField("Token privado del servidor",text:$token).textInputAutocapitalization(.never);Button("Guardar token"){s.setToken(token);token=""};Text("El token de OpenAI se configura en el servidor, no aquí.").font(.caption)};Section("Privacidad"){Toggle("Bloqueo biométrico / código",isOn:$s.data.faceID)};Section("Exportar"){ShareLink(item:s.file){Label("Exportar biblioteca JSON",systemImage:"square.and.arrow.up")};Text("El JSON no contiene archivos multimedia; respaldo integral pendiente.").font(.caption)}}.navigationTitle("Marca")}}}
