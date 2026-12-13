// Verticar - app nella barra dei menu che usa l'iPad (Sidecar) come schermo verticale.
//
// Come funziona (idea presa da drealdeal/ipad-vertical, licenza MIT):
//   1. collega l'iPad via Sidecar (framework privato SidecarCore)
//   2. crea un display virtuale verticale (API privata CGVirtualDisplay)
//   3. cattura quel display con ScreenCaptureKit e lo mostra ruotato a schermo intero sull'iPad
//   4. (opzionale) inoltra tocchi e Apple Pencil dall'iPad al display verticale
//
// Scorciatoia: Ctrl+Opzione+V alterna Verticale / Orizzontale.

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ScreenCaptureKit
import ServiceManagement

// Interfaccia in italiano se è la lingua preferita, altrimenti in inglese.
let italianUI = Locale.preferredLanguages.first?.hasPrefix("it") ?? false
func L(_ it: String, _ en: String) -> String { italianUI ? it : en }

let appName = "Verticar"
let virtualName = "Verticar"

func log(_ s: String) { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) }

// MARK: - Preferenze

enum Prefs {
    static var d: UserDefaults { .standard }
    // Scala della risoluzione verticale rispetto alla dimensione nativa Sidecar dell'iPad.
    static let scales: [(name: String, factor: CGFloat)] = [
        (L("Testo più grande", "Larger Text"), 0.8),
        (L("Predefinita", "Default"), 1.0),
        (L("Più spazio", "More Space"), 1.25),
        (L("Massimo spazio", "Most Space"), 1.5),
    ]
    static var scaleIndex: Int {
        get { let i = d.object(forKey: "scale") as? Int ?? 1; return scales.indices.contains(i) ? i : 1 }
        set { d.set(newValue, forKey: "scale") }
    }
    static var rotation: Int {               // 270 = ruotato a sinistra, 90 = a destra
        get { d.integer(forKey: "rotation") == 90 ? 90 : 270 }
        set { d.set(newValue, forKey: "rotation") }
    }
    static var sideLeft: Bool {              // display verticale a sinistra del Mac
        get { d.bool(forKey: "sideLeft") }
        set { d.set(newValue, forKey: "sideLeft") }
    }
    static var touchInput: Bool {            // inoltra tocchi / Pencil
        get { d.bool(forKey: "touchInput") }
        set { d.set(newValue, forKey: "touchInput") }
    }
    static var rotationTip: Bool {           // promemoria sul blocco rotazione (attivo di default)
        get { d.object(forKey: "rotationTip") as? Bool ?? true }
        set { d.set(newValue, forKey: "rotationTip") }
    }
    static var autoVertical: Bool {          // passa in verticale all'avvio (attivo di default)
        get { d.object(forKey: "autoVertical") as? Bool ?? true }
        set { d.set(newValue, forKey: "autoVertical") }
    }

    static func wantsPortrait(_ id: UUID?) -> Bool {
        guard let id else { return autoVertical }
        return d.object(forKey: "portrait.\(id.uuidString)") as? Bool ?? autoVertical
    }

    static func rememberPortrait(_ portrait: Bool, for id: UUID?) {
        guard let id else { return }
        d.set(portrait, forKey: "portrait.\(id.uuidString)")
    }
}

// MARK: - Sidecar (framework privato SidecarCore)

enum Sidecar {
    static let manager: NSObject? = {
        dlopen("/System/Library/PrivateFrameworks/SidecarCore.framework/SidecarCore", RTLD_NOW)
        guard let cls = NSClassFromString("SidecarDisplayManager") as? NSObject.Type else { return nil }
        return cls.perform(Selector(("sharedManager")))?.takeUnretainedValue() as? NSObject
    }()

    static func devices() -> [NSObject] {
        (manager?.perform(Selector(("devices")))?.takeUnretainedValue() as? [NSObject]) ?? []
    }

    // Il primo dispositivo disponibile non è necessariamente quello connesso.
    private static var connectedDevice: NSObject? {
        let sel = Selector(("connectedDevices"))
        guard let manager, manager.responds(to: sel) else { return nil }
        return (manager.perform(sel)?.takeUnretainedValue() as? [NSObject])?.first
    }

    static var connectedID: UUID? {
        let sel = Selector(("identifier"))
        guard let dev = connectedDevice, dev.responds(to: sel) else { return nil }
        return dev.perform(sel)?.takeUnretainedValue() as? UUID
    }

    static func deviceName() -> String? {
        guard let dev = connectedDevice ?? devices().first, dev.responds(to: Selector(("name"))) else { return nil }
        return dev.perform(Selector(("name")))?.takeUnretainedValue() as? String
    }

    static func call(_ selector: String, done: @escaping (Bool) -> Void) {
        guard let manager, let device = connectedDevice ?? devices().first else { done(false); return }
        let block: @convention(block) (NSError?) -> Void = { err in
            if let err { log("Sidecar \(selector) errore: \(err.localizedDescription)") }
            DispatchQueue.main.async { done(err == nil) }
        }
        _ = manager.perform(Selector((selector)), with: device, with: block)
    }

    static func connect(done: @escaping (Bool) -> Void) { call("connectToDevice:completion:", done: done) }
    static func disconnect(done: @escaping (Bool) -> Void) { call("disconnectFromDevice:completion:", done: done) }
}

// MARK: - Display

func displayID(of screen: NSScreen) -> CGDirectDisplayID {
    (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
}

func place(_ moves: [(CGDirectDisplayID, Int, Int)]) {
    var cfg: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&cfg) == .success else { return }
    for (id, x, y) in moves { CGConfigureDisplayOrigin(cfg, id, Int32(x), Int32(y)) }
    CGCompleteDisplayConfiguration(cfg, .forSession)
}

func onlineDisplaysDescription() -> String {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
    CGGetOnlineDisplayList(16, &ids, &n)
    return ids.prefix(Int(n)).map { "#\($0) mirrorOf=\(CGDisplayMirrorsDisplay($0)) \(CGDisplayBounds($0))" }.joined(separator: "; ")
}

func even(_ v: CGFloat) -> CGFloat { (v / 2).rounded() * 2 }

// MARK: - Vista che riceve tocchi / Pencil sull'iPad e li inoltra al display verticale

final class TouchView: NSView {
    weak var content: CALayer?
    var targetDisplay: () -> CGDirectDisplayID = { 0 }
    var enabled = false

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Punto sull'iPad (orizzontale) -> punto globale sul display verticale.
    private func map(_ event: NSEvent) -> CGPoint? {
        guard let content, let root = layer else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        let local = root.convert(p, to: content)
        let b = content.bounds
        guard b.width > 0, b.height > 0 else { return nil }
        let fx = min(max(local.x / b.width, 0), 1)
        let fyTop = min(max(1 - local.y / b.height, 0), 1)
        let d = CGDisplayBounds(targetDisplay())
        guard d.width > 0 else { return nil }
        return CGPoint(x: d.minX + fx * (d.width - 1), y: d.minY + fyTop * (d.height - 1))
    }

    private func post(_ type: CGEventType, _ button: CGMouseButton, _ event: NSEvent) {
        guard enabled, let p = map(event),
              let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return }
        if type != .mouseMoved { e.setIntegerValueField(.mouseEventClickState, value: Int64(max(event.clickCount, 1))) }
        if event.subtype == .tabletPoint || event.pressure > 0 {
            e.setDoubleValueField(.mouseEventPressure, value: Double(event.pressure))
        }
        e.post(tap: .cghidEventTap)
    }

    override func mouseDown(with e: NSEvent) { post(.leftMouseDown, .left, e) }
    override func mouseDragged(with e: NSEvent) { post(.leftMouseDragged, .left, e) }
    override func mouseUp(with e: NSEvent) { post(.leftMouseUp, .left, e) }
    override func rightMouseDown(with e: NSEvent) { post(.rightMouseDown, .right, e) }
    override func rightMouseDragged(with e: NSEvent) { post(.rightMouseDragged, .right, e) }
    override func rightMouseUp(with e: NSEvent) { post(.rightMouseUp, .right, e) }
    override func mouseMoved(with e: NSEvent) { post(.mouseMoved, .left, e) }

    override func scrollWheel(with event: NSEvent) {
        guard enabled, let p = map(event) else { return }
        CGWarpMouseCursorPosition(p)
        // Lo scorrimento sull'iPad è in coordinate orizzontali: lo ruotiamo come l'immagine.
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let (vx, vy) = Prefs.rotation == 270 ? (-dy, dx) : (dy, -dx)
        let units: CGScrollEventUnit = event.hasPreciseScrollingDeltas ? .pixel : .line
        guard let e = CGEvent(scrollWheelEvent2Source: nil, units: units, wheelCount: 2,
                              wheel1: Int32(vy.rounded()), wheel2: Int32(vx.rounded()), wheel3: 0) else { return }
        e.location = p
        e.post(tap: .cghidEventTap)
    }
}

// MARK: - Promemoria sul blocco della rotazione
//
// Il Mac non sa come è tenuto l'iPad. Senza blocco della rotazione, con l'iPad in verticale iPadOS
// raddrizza l'immagine orizzontale di Sidecar e il nostro schermo verticale appare coricato.
// Il testo è disegnato NON ruotato: è leggibile proprio in quel caso.

final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // non intercetta tocchi né clic
}

func makeRotationTip(width: CGFloat) -> NSView {
    let label = NSTextField(wrappingLabelWithString: L(
        "Immagine coricata? Gira l'iPad in orizzontale, attiva il blocco rotazione dal Centro di Controllo, poi rimettilo in verticale.",
        "Picture sideways? Turn the iPad to landscape, turn on Rotation Lock in Control Center, then turn it back to portrait."))
    label.font = .systemFont(ofSize: max(18, width * 0.022), weight: .semibold)
    label.textColor = .white
    label.alignment = .center
    label.preferredMaxLayoutWidth = width * 0.7
    let size = label.fittingSize
    let pad: CGFloat = 24
    let box = PassThroughView(frame: NSRect(x: 0, y: 0, width: size.width + pad * 2, height: size.height + pad * 2))
    box.wantsLayer = true
    box.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
    box.layer?.cornerRadius = 18
    label.frame = NSRect(x: pad, y: pad, width: size.width, height: size.height)
    box.addSubview(label)
    return box
}

// MARK: - Controller

final class Controller: NSObject, SCStreamOutput, SCStreamDelegate {
    private var virtual: CGVirtualDisplay?
    private var stream: SCStream?
    private var window: NSWindow?
    private var touchView: TouchView?
    private var tipView: NSView?
    private var lastTip = Date.distantPast
    private let content = CALayer()
    private let queue = DispatchQueue(label: "verticar.frames")
    private var busy = false
    private var quitting = false
    private var sidecarWasPresent = false
    private var deviceID: UUID?
    private var pendingRestore: DispatchWorkItem?
    var onStatus: (String) -> Void = { _ in }
    var isVertical: Bool { virtual != nil }
    var hasSidecar: Bool { sidecarScreen() != nil }

    override init() {
        super.init()
        sidecarWasPresent = hasSidecar
        deviceID = Sidecar.connectedID
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleRestore()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.quitting else { return }
            let present = self.hasSidecar
            let appeared = present && !self.sidecarWasPresent
            self.sidecarWasPresent = present
            guard !self.busy else { return }
            if present, let id = Sidecar.connectedID, id != self.deviceID {
                self.deviceID = id
                self.recoveries = 0
                if self.isVertical { self.teardown() }
                self.scheduleRestore()
                return
            }
            guard self.isVertical else {
                if appeared { self.scheduleRestore() }
                else if present { self.scheduleSave() }
                return
            }
            if !present {
                // Sidecar a volte si scollega e ricollega da solo: aspettiamo un attimo prima di arrenderci.
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak v = self.virtual] in
                    guard let v, self.virtual === v, !self.busy else { return }
                    if self.sidecarScreen() == nil { self.fail(L("iPad scollegato.", "iPad disconnected.")) } else { self.recover() }
                }
            } else if let v = self.virtual, !NSScreen.screens.contains(where: { displayID(of: $0) == v.displayID }) {
                self.recover()
            } else {
                self.relayout()
                self.scheduleSave()
            }
        }
    }

    /// Al risveglio Sidecar può essere ancora presente, ma il display virtuale no.
    private func scheduleRestore(after delay: TimeInterval = 1.5) {
        pendingRestore?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.busy, !self.quitting, self.hasSidecar else { return }
            if let v = self.virtual {
                if !NSScreen.screens.contains(where: { displayID(of: $0) == v.displayID }) { self.recover() }
                return
            }
            self.vertical(automatic: true)
        }
        pendingRestore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: Recupero finestre dallo schermo Sidecar nascosto
    //
    // In verticale lo schermo Sidecar "vero" è coperto dalla nostra finestra: un'app che si apre
    // lì resterebbe invisibile. Ogni secondo cerchiamo finestre su quello schermo e le spostiamo
    // sullo schermo verticale (serve il permesso Accessibilità).

    private var rescueTimer: Timer?

    private func startRescue() {
        rescueTimer?.invalidate()
        rescueTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.rescueWindows() }
        rescueWindows()
    }

    private func rescueWindows() {
        guard isVertical, !busy, AXIsProcessTrusted(), let side = sidecarScreen(), let v = virtual else { return }
        let sb = CGDisplayBounds(displayID(of: side)), vb = CGDisplayBounds(v.displayID)
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return }
        let me = getpid()
        for w in list {
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bd),
                  sb.contains(CGPoint(x: r.midX, y: r.midY)) else { continue }
            moveWindow(pid: pid, frame: r, from: sb, to: vb)
        }
    }

    private func moveWindow(pid: pid_t, frame r: CGRect, from sb: CGRect, to vb: CGRect) {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return }
        for win in windows {
            var posRef: CFTypeRef?, sizeRef: CFTypeRef?
            var pos = CGPoint.zero, size = CGSize.zero
            guard AXUIElementCopyAttributeValue(win, kAXPositionAttribute as CFString, &posRef) == .success,
                  AXUIElementCopyAttributeValue(win, kAXSizeAttribute as CFString, &sizeRef) == .success,
                  AXValueGetValue(posRef as! AXValue, .cgPoint, &pos),
                  AXValueGetValue(sizeRef as! AXValue, .cgSize, &size),
                  abs(pos.x - r.minX) < 4, abs(pos.y - r.minY) < 4,
                  abs(size.width - r.width) < 4, abs(size.height - r.height) < 4 else { continue }
            // Ridimensiona se non entra nello schermo verticale, poi mantiene la posizione relativa.
            let top: CGFloat = 30
            var newSize = CGSize(width: min(size.width, vb.width), height: min(size.height, vb.height - top))
            if newSize != size, let sv = AXValueCreate(.cgSize, &newSize) {
                AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sv)
            }
            var p = CGPoint(x: vb.minX + (pos.x - sb.minX), y: vb.minY + (pos.y - sb.minY))
            p.x = max(vb.minX, min(p.x, vb.maxX - newSize.width))
            p.y = max(vb.minY + top, min(p.y, vb.maxY - newSize.height))
            if let pv = AXValueCreate(.cgPoint, &p) {
                AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, pv)
                log("Finestra spostata dallo schermo nascosto (pid \(pid))")
            }
        }
    }

    // MARK: Memoria della disposizione schermi
    //
    // Per ogni combinazione di monitor collegati salviamo l'origine di ogni schermo, separatamente
    // per la modalità verticale e orizzontale. Così quando l'utente sposta gli schermi in
    // Impostazioni di Sistema > Schermi, al prossimo avvio li ritrova dove li aveva messi.

    private var ignoreChangesUntil = Date.distantPast
    private var pendingSave: DispatchWorkItem?

    private func key(of id: CGDirectDisplayID) -> String {
        if id == virtual?.displayID { return "virtual" }
        if let side = sidecarScreen(), displayID(of: side) == id { return "sidecar" }
        if CGDisplayIsBuiltin(id) != 0 { return "builtin" }
        return "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))"
    }

    /// Identifica la combinazione di monitor fisici collegati (escluso iPad e schermo virtuale).
    private func configKey() -> String {
        let keys = NSScreen.screens.map { key(of: displayID(of: $0)) }.filter { $0 != "virtual" && $0 != "sidecar" }
        return (isVertical ? "V|" : "H|") + keys.sorted().joined(separator: ",")
    }

    private var savedLayouts: [String: [String: [Int]]] {
        get { UserDefaults.standard.dictionary(forKey: "layouts") as? [String: [String: [Int]]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "layouts") }
    }

    /// Sposta gli schermi senza scambiare la nostra mossa per una modifica dell'utente.
    private func move(_ moves: [(CGDirectDisplayID, Int, Int)]) {
        ignoreChangesUntil = Date().addingTimeInterval(2.5)
        pendingSave?.cancel()
        place(moves)
    }

    fileprivate func scheduleSave() {
        guard Date() > ignoreChangesUntil else { return }
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveLayout() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func saveLayout() {
        guard !busy, Date() > ignoreChangesUntil, sidecarScreen() != nil else { return }
        var layout: [String: [Int]] = [:]
        for s in NSScreen.screens {
            let id = displayID(of: s)
            let k = key(of: id)
            if isVertical && k == "sidecar" { continue }      // in verticale l'iPad "vero" è parcheggiato
            let b = CGDisplayBounds(id)
            layout[k] = [Int(b.minX), Int(b.minY)]
        }
        let ck = configKey()
        guard savedLayouts[ck] != layout else { return }
        savedLayouts[ck] = layout
        log("Disposizione salvata (\(isVertical ? "verticale" : "orizzontale"))")
        if isVertical { park() }   // l'utente potrebbe aver avvicinato l'iPad nascosto: lo rimettiamo in angolo
    }

    /// Ripristina la disposizione salvata per la modalità e i monitor attuali. Restituisce false se non c'è.
    private func restoreLayout(parkSidecar: Bool) -> Bool {
        guard let layout = savedLayouts[configKey()] else { return false }
        var moves: [(CGDirectDisplayID, Int, Int)] = []
        var rects: [CGRect] = []
        let sideID = sidecarScreen().map(displayID(of:))
        for s in NSScreen.screens {
            let id = displayID(of: s)
            if parkSidecar && id == sideID { continue }
            let b = CGDisplayBounds(id)
            if let o = layout[key(of: id)], o.count == 2 {
                moves.append((id, o[0], o[1]))
                rects.append(CGRect(x: CGFloat(o[0]), y: CGFloat(o[1]), width: b.width, height: b.height))
            } else {
                rects.append(b)
            }
        }
        if parkSidecar, let sideID, let p = parkingOrigin(for: sideID, around: rects) { moves.append((sideID, p.0, p.1)) }
        move(moves)
        return true
    }

    /// Posizione "angolo contro angolo" per lo schermo Sidecar nascosto, così il puntatore non ci entra.
    /// Cerchiamo un angolo di uno schermo lontano da tutti gli altri: se fosse vicino a un altro schermo,
    /// macOS lo "aggancerebbe" a quel bordo e il puntatore potrebbe finirci dentro.
    private func parkingOrigin(for sideID: CGDirectDisplayID, around rects: [CGRect]) -> (Int, Int)? {
        let sb = CGDisplayBounds(sideID)
        let w = sb.width, h = sb.height, margin: CGFloat = 150
        let anchors = rects.sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        for a in anchors {
            let corners = [(a.minX - w, a.minY - h), (a.maxX, a.minY - h), (a.minX - w, a.maxY), (a.maxX, a.maxY)]
            for (x, y) in corners {
                let r = CGRect(x: x, y: y, width: w, height: h)
                let free = rects.allSatisfy { o in
                    o == a ? o.intersection(r).isNull || o.intersection(r).isEmpty
                           : !o.insetBy(dx: -margin, dy: -margin).intersects(r)
                }
                if free { return (Int(x), Int(y)) }
            }
        }
        guard let top = anchors.first else { return nil }
        return (Int(top.minX - w), Int(top.minY - h))
    }

    private func park() {
        guard let side = sidecarScreen() else { return }
        let sideID = displayID(of: side)
        let rects = NSScreen.screens.map { displayID(of: $0) }.filter { $0 != sideID }.map(CGDisplayBounds)
        guard let p = parkingOrigin(for: sideID, around: rects) else { return }
        let cur = CGDisplayBounds(sideID)
        if Int(cur.minX) == p.0 && Int(cur.minY) == p.1 { return }
        move([(sideID, p.0, p.1)])
    }

    func forgetLayout() {
        savedLayouts = [:]
        onStatus(L("Disposizione schermi dimenticata", "Saved display arrangement cleared"))
        if isVertical { arrange(useSaved: false) }
    }

    func sidecarScreen() -> NSScreen? {
        let vid = virtual?.displayID ?? 0
        let others = NSScreen.screens.filter {
            let id = displayID(of: $0)
            return id != vid && CGDisplayIsBuiltin(id) == 0 && $0.localizedName != virtualName
        }
        // Solo schermi con nome Sidecar/iPad: mai un monitor esterno qualsiasi.
        return others.first { s in ["sidecar", "ipad"].contains { s.localizedName.lowercased().contains($0) } }
    }

    private func ensureSidecar(_ then: @escaping (Bool) -> Void) {
        if sidecarScreen() != nil { then(true); return }
        guard !Sidecar.devices().isEmpty else { then(false); return }
        let name = Sidecar.deviceName() ?? "iPad"
        onStatus(L("Connessione a \(name)...", "Connecting to \(name)..."))
        Sidecar.connect { _ in self.waitFor({ self.sidecarScreen() != nil }, tries: 24) { then($0) } }
    }

    private func waitFor(_ cond: @escaping () -> Bool, tries: Int, _ then: @escaping (Bool) -> Void) {
        if cond() { then(true); return }
        if tries <= 0 { then(false); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.waitFor(cond, tries: tries - 1, then) }
    }

    /// Dimensione verticale in punti, ricavata dalla dimensione Sidecar dell'iPad.
    func portraitPoints(for side: NSScreen) -> CGSize {
        let f = Prefs.scales[Prefs.scaleIndex].factor
        let w = min(side.frame.width, side.frame.height), h = max(side.frame.width, side.frame.height)
        return CGSize(width: even(w * f), height: even(h * f))
    }

    // MARK: Verticale

    func vertical(automatic: Bool = false) {
        guard !quitting else { return }
        if !automatic {
            pendingRestore?.cancel()
            recoveries = 0
        }
        if isVertical || busy {
            if !automatic && hasSidecar { Prefs.rememberPortrait(true, for: Sidecar.connectedID) }
            return
        }
        if automatic && hasSidecar && !Prefs.wantsPortrait(Sidecar.connectedID) { return }
        // Prima di cambiare modalità memorizziamo la disposizione orizzontale attuale.
        if sidecarScreen() != nil && savedLayouts[configKey()] == nil { pendingSave?.cancel(); saveLayout() }
        busy = true
        ensureSidecar { ok in
            guard self.busy, !self.quitting else { return }
            guard ok, let side = self.sidecarScreen() else {
                self.busy = false
                self.onStatus(L("iPad non trovato. Collegalo (USB o stessa rete/ID Apple) e sbloccalo.", "iPad not found. Connect it (USB, or same network and Apple Account) and unlock it."))
                return
            }
            self.deviceID = Sidecar.connectedID
            if automatic {
                guard Prefs.wantsPortrait(self.deviceID) else { self.busy = false; return }
            } else { Prefs.rememberPortrait(true, for: self.deviceID) }
            self.onStatus(L("Avvio modalità verticale...", "Starting portrait mode..."))
            let pts = self.portraitPoints(for: side)
            let sideID = displayID(of: side)

            let d = CGVirtualDisplayDescriptor()
            d.queue = DispatchQueue.main
            d.name = virtualName
            d.maxPixelsWide = UInt(pts.width * 2)
            d.maxPixelsHigh = UInt(pts.height * 2)
            d.sizeInMillimeters = CGSize(width: 158, height: 227)
            d.vendorID = 0x1D0C; d.productID = 0x5643; d.serialNum = 1
            let s = CGVirtualDisplaySettings()
            s.hiDPI = 1
            s.modes = [CGVirtualDisplayMode(width: UInt(pts.width), height: UInt(pts.height), refreshRate: 60)]
            guard let v = CGVirtualDisplay(descriptor: d), v.applySettings(s) else {
                self.recover(L("Impossibile creare il display verticale.", "Could not create the portrait display."))
                return
            }
            self.virtual = v

            self.waitFor({ NSScreen.screens.contains { displayID(of: $0) == v.displayID } }, tries: 20) { found in
                guard self.virtual === v else { return }
                guard found else { self.recover(L("Il display verticale non è comparso.", "The portrait display did not appear.")); return }
                // macOS può ricordare un mirroring (Sidecar come copia di Verticar): lo annulliamo,
                // altrimenti lo schermo Sidecar sparisce e non abbiamo dove disegnare.
                self.unmirror(sideID)
                self.waitFor({ self.sidecarScreen() != nil }, tries: 10) { _ in self.continueVertical(v, pts: pts) }
            }
        }
    }

    private func unmirror(_ id: CGDirectDisplayID) {
        guard CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay else { return }
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success else { return }
        CGConfigureDisplayMirrorOfDisplay(cfg, id, kCGNullDirectDisplay)
        let r = CGCompleteDisplayConfiguration(cfg, .forSession)
        log("Mirroring dello schermo Sidecar annullato: \(r == .success ? "ok" : "errore \(r.rawValue)")")
    }

    private func continueVertical(_ v: CGVirtualDisplay, pts: CGSize) {
        guard virtual === v else { return }
        guard let side = sidecarScreen() else { recover(); return }
        selectHiDPIMode(v.displayID, points: pts)
        arrange()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak v] in
            if let v, self.virtual === v { self.startCapture(v, side: side) }
        }
    }

    /// macOS a volte sceglie la modalità a 1x (testo minuscolo): forziamo quella Retina (2x).
    private func selectHiDPIMode(_ id: CGDirectDisplayID, points: CGSize) {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(id, opts) as? [CGDisplayMode] else { return }
        let hidpi = modes.filter { $0.pixelWidth == $0.width * 2 }
        let best = hidpi.first { $0.width == Int(points.width) && $0.height == Int(points.height) }
            ?? hidpi.min { abs($0.width - Int(points.width)) < abs($1.width - Int(points.width)) }
        guard let best else { log("Nessuna modalità Retina disponibile"); return }
        let current = CGDisplayCopyDisplayMode(id)
        if current?.width == best.width && current?.pixelWidth == best.pixelWidth { return }
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success else { return }
        CGConfigureDisplayWithDisplayMode(cfg, id, best, nil)
        let r = CGCompleteDisplayConfiguration(cfg, .forSession)
        log("Modalità \(best.width)x\(best.height) @\(best.pixelWidth)x\(best.pixelHeight): \(r == .success ? "ok" : "errore \(r.rawValue)")")
    }

    /// Ripristina la disposizione salvata; se non c'è, mette il display verticale accanto allo schermo
    /// principale. In entrambi i casi "parcheggia" il desktop Sidecar orizzontale in un angolo.
    private func arrange(useSaved: Bool = true) {
        guard let v = virtual, let side = sidecarScreen() else { return }
        if useSaved && restoreLayout(parkSidecar: true) { log("Disposizione verticale ripristinata"); return }
        let main = CGDisplayBounds(CGMainDisplayID())
        let vb = CGDisplayBounds(v.displayID)
        let sid = displayID(of: side)
        let vx = Prefs.sideLeft ? -Int(vb.width) : Int(main.width)
        var rects = NSScreen.screens.map { displayID(of: $0) }
            .filter { $0 != sid && $0 != v.displayID }.map(CGDisplayBounds)
        rects.append(CGRect(x: CGFloat(vx), y: 0, width: vb.width, height: vb.height))
        var moves = [(v.displayID, vx, 0)]
        if let p = parkingOrigin(for: sid, around: rects) { moves.append((sid, p.0, p.1)) }
        move(moves)
    }

    private func startCapture(_ v: CGVirtualDisplay, side: NSScreen) {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { [weak v] shareable, err in
            DispatchQueue.main.async {
                guard let v, self.virtual === v else { return }
                if err != nil {
                    self.fail(L("Consenti '\(appName)' in Privacy e sicurezza > Registrazione schermo e audio di sistema, poi riprova.", "Allow '\(appName)' in Privacy & Security > Screen & System Audio Recording, then try again."))
                    CGRequestScreenCaptureAccess()
                    return
                }
                guard let display = shareable?.displays.first(where: { $0.displayID == v.displayID }) else {
                    self.recover(L("Il display verticale non è catturabile.", "The portrait display cannot be captured."))
                    return
                }
                let scale = side.backingScaleFactor
                let cfg = SCStreamConfiguration()
                cfg.width = Int(min(side.frame.width, side.frame.height) * scale)
                cfg.height = Int(max(side.frame.width, side.frame.height) * scale)
                cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                cfg.showsCursor = true
                cfg.pixelFormat = kCVPixelFormatType_32BGRA
                cfg.queueDepth = 4
                let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: cfg, delegate: self)
                do {
                    try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue)
                } catch { self.fail(L("Errore cattura: \(error.localizedDescription)", "Capture error: \(error.localizedDescription)")); return }
                stream.startCapture { [weak v] err in
                    DispatchQueue.main.async {
                        guard let v, self.virtual === v else { stream.stopCapture(completionHandler: nil); return }
                        if let err { self.fail(L("Cattura non riuscita: \(err.localizedDescription)", "Capture failed: \(err.localizedDescription)")); return }
                        self.stream = stream
                        guard self.showWindow() else { self.busy = false; self.recover(); return }
                        self.busy = false
                        self.startRescue()
                        self.showRotationTip()
                        self.onStatus(L("Verticale attivo", "Portrait mode is on"))
                    }
                }
            }
        }
    }

    @discardableResult
    private func showWindow() -> Bool {
        guard let screen = sidecarScreen() else { log("Il display dell'iPad è scomparso. Schermi: " + NSScreen.screens.map { "\($0.localizedName) #\(displayID(of: $0))" }.joined(separator: ", ") + " virtuale #\(virtual?.displayID ?? 0) online: " + onlineDisplaysDescription()); return false }
        let w = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        w.backgroundColor = .black
        w.isOpaque = true
        w.hasShadow = false
        w.acceptsMouseMovedEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        w.isReleasedWhenClosed = false
        let view = TouchView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        view.content = content
        view.targetDisplay = { [weak self] in self?.virtual?.displayID ?? 0 }
        content.contentsGravity = .resizeAspect
        view.layer?.addSublayer(content)
        w.contentView = view
        touchView = view
        window = w
        applyTouchSetting()
        relayout()
        w.orderFrontRegardless()
        return true
    }

    /// Mostra il promemoria per 8 secondi, non più di una volta al minuto (i ripristini automatici non lo ripetono).
    private func showRotationTip() {
        guard Prefs.rotationTip, let root = window?.contentView, Date().timeIntervalSince(lastTip) > 60 else { return }
        lastTip = Date()
        let tip = makeRotationTip(width: root.bounds.width)
        root.addSubview(tip)
        tipView = tip
        relayout()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self, weak tip] in
            guard let tip else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.6
                tip.animator().alphaValue = 0
            }, completionHandler: {
                tip.removeFromSuperview()
                if self?.tipView === tip { self?.tipView = nil }
            })
        }
    }

    func hideRotationTip() {
        tipView?.removeFromSuperview()
        tipView = nil
    }

    private func relayout() {
        guard let w = window, let screen = sidecarScreen() else { return }
        if w.frame != screen.frame { w.setFrame(screen.frame, display: true) }
        guard let size = w.contentView?.bounds.size else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        // L'immagine verticale viene "coricata" per riempire la superficie orizzontale di Sidecar.
        content.bounds = CGRect(x: 0, y: 0, width: size.height, height: size.width)
        content.position = CGPoint(x: size.width / 2, y: size.height / 2)
        content.setAffineTransform(CGAffineTransform(rotationAngle: Prefs.rotation == 270 ? .pi / 2 : -.pi / 2))
        CATransaction.commit()
        if let tip = tipView, let root = w.contentView {
            tip.setFrameOrigin(NSPoint(x: (root.bounds.width - tip.frame.width) / 2, y: (root.bounds.height - tip.frame.height) / 2))
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let pb = sampleBuffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pb)?.takeUnretainedValue() else { return }
        DispatchQueue.main.async {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            self.content.contents = surface
            CATransaction.commit()
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            guard self.stream === stream else { return }
            log("Cattura interrotta: \(error.localizedDescription)")
            self.recover()
        }
    }

    /// Se Sidecar si riconfigura, macOS può far sparire il display virtuale: lo ricreiamo da soli.
    private var recoveries = 0
    private var lastRecovery = Date.distantPast
    private func recover(_ message: String? = nil) {
        if Date().timeIntervalSince(lastRecovery) > 60 { recoveries = 0 }
        recoveries += 1
        lastRecovery = Date()
        guard recoveries <= 3 else {
            fail(message ?? L("Lo schermo verticale continua a sparire. Riprova con Ctrl+Opzione+V.", "The portrait display keeps disappearing. Try again with Ctrl+Option+V."))
            return
        }
        teardown()
        onStatus(L("Ripristino modalità verticale...", "Restoring portrait mode..."))
        scheduleRestore(after: 2)
    }

    private func fail(_ message: String) {
        log(message)
        teardown()
        onStatus(message)
    }

    private func teardown() {
        pendingRestore?.cancel()
        hideRotationTip()
        rescueTimer?.invalidate()
        rescueTimer = nil
        busy = false
        stream?.stopCapture(completionHandler: nil)
        stream = nil
        window?.orderOut(nil)
        window = nil
        touchView = nil
        content.contents = nil
        content.removeFromSuperlayer()
        virtual = nil   // rilasciare l'oggetto rimuove il display virtuale
    }

    // MARK: Orizzontale

    func horizontal() {
        teardown()
        ensureSidecar { ok in
            guard ok, let side = self.sidecarScreen() else { self.onStatus(L("iPad non trovato.", "iPad not found.")); return }
            Prefs.rememberPortrait(false, for: Sidecar.connectedID)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                guard !self.isVertical, !self.busy, !self.quitting, self.hasSidecar else { return }
                if !self.restoreLayout(parkSidecar: false) {
                    let mainW = Int(CGDisplayBounds(CGMainDisplayID()).width)
                    self.move([(displayID(of: side), Prefs.sideLeft ? -Int(side.frame.width) : mainW, 0)])
                }
                self.onStatus(L("Orizzontale attivo", "Landscape mode is on"))
            }
        }
    }

    func toggle() { isVertical ? horizontal() : vertical() }

    // MARK: Uscita

    /// Toglie il display verticale e rimette la disposizione orizzontale salvata, poi chiama `done`.
    /// A differenza di horizontal() non ricollega mai l'iPad.
    func prepareToQuit(_ done: @escaping () -> Void) {
        guard !quitting else { return }     // la prima richiesta di uscita chiuderà l'app
        quitting = true
        pendingSave?.cancel()
        teardown()
        waitFor({ self.sidecarScreen() != nil }, tries: 4) { present in
            guard present else {
                log("Uscita: iPad non presente, nessun ripristino")
                done()
                return
            }
            // macOS impiega un attimo a riassestare gli schermi dopo la rimozione di quello virtuale.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let restored = self.restoreLayout(parkSidecar: false)
                log(restored ? "Uscita: disposizione orizzontale ripristinata" : "Uscita: nessuna disposizione salvata")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { done() }
            }
        }
    }

    private func restartIfVertical(_ savedMsg: String) {
        guard isVertical else { onStatus(savedMsg); return }
        teardown()
        scheduleRestore()
    }

    func setScale(_ index: Int) {
        Prefs.scaleIndex = index
        restartIfVertical(L("Risoluzione salvata per la prossima volta", "Resolution saved for next time"))
    }

    func flip() {
        Prefs.rotation = Prefs.rotation == 270 ? 90 : 270
        relayout()
        onStatus(isVertical ? L("Ruotato di 180°", "Rotated 180°") : L("Rotazione salvata", "Rotation saved"))
    }

    func toggleSide() {
        Prefs.sideLeft.toggle()
        if isVertical { savedLayouts[configKey()] = nil; arrange(useSaved: false) }
        onStatus(Prefs.sideLeft ? L("iPad a sinistra del Mac", "iPad on the Left of the Mac") : L("iPad a destra del Mac", "iPad on the right of the Mac"))
    }

    func applyTouchSetting() {
        let on = Prefs.touchInput
        if on && !AXIsProcessTrusted() {
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(opts)
            onStatus(L("Consenti '\(appName)' in Privacy e sicurezza > Accessibilità per usare touch e Pencil.", "Allow '\(appName)' in Privacy & Security > Accessibility to use touch and Pencil."))
        }
        touchView?.enabled = on
        window?.ignoresMouseEvents = !on
    }

    func disconnect() {
        teardown()
        Sidecar.disconnect { _ in self.onStatus(L("iPad scollegato", "iPad disconnected")) }
    }
}

// MARK: - App (solo barra dei menu)

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static var shared: AppDelegate!
    let controller = Controller()
    var statusItem: NSStatusItem!
    var status = L("Ctrl+Opzione+V alterna Verticale / Orizzontale", "Ctrl+Option+V switches Portrait / Landscape")

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        controller.onStatus = { [weak self] text in
            self?.status = text
            self?.updateIcon()
            log(text)
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()
        registerHotKey()

        if CommandLine.arguments.contains("--vertical") { controller.vertical() }
        else if CommandLine.arguments.contains("--horizontal") { controller.horizontal() }
        else if controller.hasSidecar || Prefs.autoVertical { controller.vertical(automatic: true) }
    }

    /// Aprire di nuovo l'app (dal Finder, Launchpad o Spotlight) mentre è già attiva alterna le modalità.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        toggle()
        return false
    }

    func toggle() {
        controller.toggle()
    }

    /// Vale per ogni uscita normale: menu, Cmd+Q, Apple Event, logout.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard controller.isVertical else { return .terminateNow }   // in orizzontale non c'è nulla da rimettere a posto
        controller.prepareToQuit { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    func updateIcon() {
        statusItem.button?.image = NSImage(systemSymbolName: controller.isVertical ? "ipad" : "ipad.landscape",
                                           accessibilityDescription: appName)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let device = Sidecar.deviceName()

        menu.addItem(.sectionHeader(title: device.map { L("Orientamento – \($0)", "Orientation – \($0)") } ?? L("Orientamento", "Orientation")))
        menu.addItem(item(L("Verticale", "Portrait"), #selector(vertical), symbol: "ipad", on: controller.isVertical, key: ""))
        menu.addItem(item(L("Orizzontale", "Landscape"), #selector(horizontal), symbol: "ipad.landscape",
                          on: !controller.isVertical && controller.hasSidecar))
        menu.addItem(item(L("Ruota di 180°", "Rotate 180°"), #selector(flip), symbol: "arrow.triangle.2.circlepath"))
        menu.addItem(item(L("iPad a sinistra del Mac", "iPad on the Left of the Mac"), #selector(toggleSide), symbol: "rectangle.lefthalf.inset.filled",
                          on: Prefs.sideLeft))
        menu.addItem(item(L("Ripristina disposizione predefinita", "Reset Display Arrangement"), #selector(forgetLayout), symbol: "arrow.uturn.backward"))

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: L("Risoluzione verticale", "Portrait Resolution")))
        let side = controller.sidecarScreen()
        for (i, s) in Prefs.scales.enumerated() {
            var title = s.name
            if let side {
                let w = even(min(side.frame.width, side.frame.height) * s.factor)
                let h = even(max(side.frame.width, side.frame.height) * s.factor)
                title += " – \(Int(w)) × \(Int(h))"
            }
            let it = item(title, #selector(scalePicked(_:)), on: i == Prefs.scaleIndex)
            it.tag = i
            menu.addItem(it)
        }

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: L("Opzioni", "Options")))
        menu.addItem(item(L("Touch e Apple Pencil (beta)", "Touch and Apple Pencil (beta)"), #selector(toggleTouch), symbol: "pencil.tip", on: Prefs.touchInput))
        menu.addItem(item(L("Promemoria blocco rotazione", "Rotation Lock Reminder"), #selector(toggleRotationTip), symbol: "lock.rotation", on: Prefs.rotationTip))
        menu.addItem(item(L("Verticale all'avvio", "Portrait on Launch"), #selector(toggleAuto), symbol: "bolt", on: Prefs.autoVertical))
        menu.addItem(item(L("Apri al login", "Open at Login"), #selector(toggleLogin), symbol: "power",
                          on: SMAppService.mainApp.status == .enabled))

        menu.addItem(.separator())
        let info = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        menu.addItem(item(L("Scollega iPad", "Disconnect iPad"), #selector(disconnect), symbol: "cable.connector.slash"))
        menu.addItem(item(L("Esci", "Quit Verticar"), #selector(quit), key: "q"))
    }

    func item(_ title: String, _ action: Selector, symbol: String? = nil, on: Bool = false, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        i.state = on ? .on : .off
        if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return i
    }

    func registerHotKey() {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x53435654), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { AppDelegate.shared.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    @objc func vertical() { controller.vertical() }
    @objc func horizontal() { controller.horizontal() }
    @objc func flip() { controller.flip() }
    @objc func toggleSide() { controller.toggleSide() }
    @objc func forgetLayout() { controller.forgetLayout() }
    @objc func scalePicked(_ sender: NSMenuItem) { controller.setScale(sender.tag) }
    @objc func toggleTouch() { Prefs.touchInput.toggle(); controller.applyTouchSetting() }
    @objc func toggleAuto() { Prefs.autoVertical.toggle() }
    @objc func toggleRotationTip() {
        Prefs.rotationTip.toggle()
        if !Prefs.rotationTip { controller.hideRotationTip() }
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { status = L("Apri al login: \(error.localizedDescription)", "Open at Login: \(error.localizedDescription)") }
    }
    @objc func disconnect() { controller.disconnect() }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
