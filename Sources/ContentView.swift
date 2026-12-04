import SwiftUI
import SceneKit

@main
struct PocketCraftApp: App {
    var body: some Scene {
        WindowGroup {
            RootView().preferredColorScheme(.dark)
        }
    }
}

enum BlockType: Int, CaseIterable {
    case grass = 0, dirt, stone, wood, diamond, leaves
    var title: String { ["Трава", "Земля", "Камень", "Дерево", "Алмаз", "Листва"][rawValue] }
    var swiftColor: Color {
        [
            Color(red: 0.30, green: 0.68, blue: 0.32),
            Color(red: 0.55, green: 0.38, blue: 0.24),
            Color(red: 0.52, green: 0.55, blue: 0.60),
            Color(red: 0.68, green: 0.48, blue: 0.26),
            Color(red: 0.22, green: 0.78, blue: 0.92),
            Color(red: 0.18, green: 0.52, blue: 0.22)
        ][rawValue]
    }
    var uiColor: UIColor { UIColor(swiftColor) }
}

struct RootView: View {
    @State private var inGame = false
    @State private var flatWorld = false
    @State private var worldSeed = Int.random(in: 1000...9999)
    
    var body: some View {
        if inGame {
            CraftGameView(flatWorld: flatWorld, seed: worldSeed, onExit: { inGame = false })
        } else {
            ZStack {
                LinearGradient(colors: [Color(red: 0.08, green: 0.10, blue: 0.15), Color(red: 0.04, green: 0.05, blue: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                VStack(spacing: 22) {
                    VStack(spacing: 6) {
                        Text("PocketCraft").font(.system(size: 38, weight: .bold, design: .rounded)).foregroundColor(.white)
                        Text("v3.0 • Горы, деревья и авто-ломание • Сид #\(worldSeed)").font(.system(.subheadline, design: .rounded)).foregroundColor(.white.opacity(0.55))
                    }
                    HStack(spacing: 12) {
                        Button(action: { flatWorld.toggle() }) {
                            Label(flatWorld ? "Плоский мир" : "Высокие горы", systemImage: flatWorld ? "square.split.1x2" : "mountain.2.fill")
                                .font(.system(.subheadline, design: .rounded).weight(.medium)).foregroundColor(.white)
                                .padding(.horizontal, 16).padding(.vertical, 12).background(Color.white.opacity(0.1)).cornerRadius(12)
                        }
                        Button(action: { worldSeed = Int.random(in: 1000...9999) }) {
                            Label("Новый сид", systemImage: "dice.fill")
                                .font(.system(.subheadline, design: .rounded).weight(.medium)).foregroundColor(.white)
                                .padding(.horizontal, 16).padding(.vertical, 12).background(Color.white.opacity(0.1)).cornerRadius(12)
                        }
                    }
                    Button(action: { inGame = true }) {
                        Text("Играть").font(.system(.headline, design: .rounded).weight(.bold)).foregroundColor(.black)
                            .frame(width: 220, height: 50).background(Color(red: 0.96, green: 0.76, blue: 0.26)).cornerRadius(14)
                    }
                }
            }
        }
    }
}
struct WorldViewRepresentable: UIViewRepresentable {
    let scene: SCNScene
    let cameraNode: SCNNode
    let onTap: (CGPoint) -> Void
    let onHoldTick: (CGPoint) -> Void
    let onPan: (CGFloat, CGFloat) -> Void
    
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.pointOfView = cameraNode
        view.backgroundColor = UIColor(red: 0.45, green: 0.72, blue: 0.98, alpha: 1)
        view.antialiasingMode = .none
        
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleHold(_:)))
        hold.minimumPressDuration = 0.24
        hold.allowableMovement = 500
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.require(toFail: hold)
        
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(pan)
        return view
    }
    
    func updateUIView(_ uiView: SCNView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    
    class Coordinator: NSObject {
        var parent: WorldViewRepresentable
        var lastPoint: CGPoint = .zero
        var holdTimer: Timer?
        var currentHoldLoc: CGPoint = .zero
        
        init(_ parent: WorldViewRepresentable) { self.parent = parent }
        
        @objc func handleTap(_ g: UITapGestureRecognizer) { parent.onTap(g.location(in: g.view)) }
        
        @objc func handleHold(_ g: UILongPressGestureRecognizer) {
            currentHoldLoc = g.location(in: g.view)
            if g.state == .began {
                parent.onHoldTick(currentHoldLoc)
                holdTimer?.invalidate()
                holdTimer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: true) { [weak self] _ in
                    guard let self = self else { return }
                    self.parent.onHoldTick(self.currentHoldLoc)
                }
            } else if g.state == .ended || g.state == .cancelled || g.state == .failed {
                holdTimer?.invalidate()
                holdTimer = nil
            }
        }
        
        @objc func handlePan(_ g: UIPanGestureRecognizer) {
            let p = g.translation(in: g.view)
            if g.state == .began { lastPoint = .zero }
            parent.onPan(p.x - lastPoint.x, p.y - lastPoint.y)
            lastPoint = p
        }
    }
}

class CraftController: ObservableObject {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    var yaw: Float = 0, pitch: Float = -0.25
    var selectedBlock: BlockType = .grass
    var boxCache: [BlockType: SCNBox] = [:]
    var blocksMap: [String: SCNNode] = [:]
    var worldData: [String: BlockType] = [:]
    
    var playerPos = SCNVector3(0, 9, 8)
    var velY: Float = 0
    @Published var isFlying = false
    @Published var isSneaking = false
    var holdingUp = false, holdingDown = false
    var lastJumpTime: Date = .distantPast
    var joyX: Float = 0, joyY: Float = 0
    
    func buildWorld(flat: Bool, seed: Int) {
        scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
        blocksMap.removeAll(); worldData.removeAll()
        
        for b in BlockType.allCases {
            let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)
            let mat = SCNMaterial(); mat.diffuse.contents = b.uiColor
            box.materials = [mat]; boxCache[b] = box
        }
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 950
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0); scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 450
        scene.rootNode.addChildNode(amb)
        cameraNode.camera = SCNCamera(); cameraNode.camera?.zNear = 0.1
        scene.rootNode.addChildNode(cameraNode)
        
        let s = Double(seed)
        for x in -11...11 {
            for z in -11...11 {
                let n1 = sin(Double(x) * 0.25 + s) * cos(Double(z) * 0.25 - s)
                let n2 = sin(Double(x + z) * 0.15 + s * 0.5)
                let h = flat ? 0 : Int((n1 + n2) * 3.8)
                for y in -3...h {
                    worldData["\(x)_\(y)_\(z)"] = (y == h) ? .grass : (y >= h - 1 ? .dirt : .stone)
                }
                // Генерация редких деревьев от сида
                if !flat && abs(x) < 9 && abs(z) < 9 && ((x * 73 + z * 37 + seed) % 29 == 0) {
                    for ty in 1...3 { worldData["\(x)_\(h + ty)_\(z)"] = .wood }
                    for lx in -1...1 {
                        for lz in -1...1 {
                            worldData["\(x + lx)_\(h + 4)_\(z + lz)"] = .leaves
                        }
                    }
                    worldData["\(x)_\(h + 5)_\(z)"] = .leaves
                }
            }
        }
        
        // Спавним только видимые грани (экономит 80% памяти iPhone 11!)
        for (key, type) in worldData {
            let parts = key.split(separator: "_").compactMap { Int($0) }
            if parts.count == 3, isExposed(x: parts[0], y: parts[1], z: parts[2]) {
                spawnNode(x: parts[0], y: parts[1], z: parts[2], type: type)
            }
        }
        playerPos = SCNVector3(0, 9, 8); velY = 0; isFlying = false
    }
    func isExposed(x: Int, y: Int, z: Int) -> Bool {
        let dirs = [(1,0,0), (-1,0,0), (0,1,0), (0,-1,0), (0,0,1), (0,0,-1)]
        for (dx, dy, dz) in dirs {
            if worldData["\(x + dx)_\(y + dy)_\(z + dz)"] == nil { return true }
        }
        return false
    }
    
    func spawnNode(x: Int, y: Int, z: Int, type: BlockType) {
        let key = "\(x)_\(y)_\(z)"
        if blocksMap[key] != nil { return }
        let node = SCNNode(geometry: boxCache[type])
        node.position = SCNVector3(Float(x), Float(y), Float(z))
        node.name = key
        scene.rootNode.addChildNode(node)
        blocksMap[key] = node
    }
    
    func addBlock(x: Int, y: Int, z: Int, type: BlockType) {
        let key = "\(x)_\(y)_\(z)"
        if worldData[key] != nil { return }
        worldData[key] = type
        spawnNode(x: x, y: y, z: z, type: type)
    }
    
    func removeBlock(x: Int, y: Int, z: Int) {
        let key = "\(x)_\(y)_\(z)"
        worldData.removeValue(forKey: key)
        blocksMap[key]?.removeFromParentNode()
        blocksMap.removeValue(forKey: key)
        
        let dirs = [(1,0,0), (-1,0,0), (0,1,0), (0,-1,0), (0,0,1), (0,0,-1)]
        for (dx, dy, dz) in dirs {
            let nx = x + dx, ny = y + dy, nz = z + dz
            let nKey = "\(nx)_\(ny)_\(nz)"
            if let neighborType = worldData[nKey], blocksMap[nKey] == nil {
                spawnNode(x: nx, y: ny, z: nz, type: neighborType)
            }
        }
    }
    
    func handleWorldTouch(at point: CGPoint, in scnView: SCNView?, place: Bool) {
        guard let view = scnView else { return }
        let hits = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        guard let hit = hits.first(where: { $0.node.name != nil }) else { return }
        let p = hit.node.position
        if place {
            let n = hit.localNormal
            addBlock(x: Int(round(p.x + n.x)), y: Int(round(p.y + n.y)), z: Int(round(p.z + n.z)), type: selectedBlock)
        } else {
            removeBlock(x: Int(round(p.x)), y: Int(round(p.y)), z: Int(round(p.z)))
        }
    }
    
    func pressJump() {
        let now = Date()
        if now.timeIntervalSince(lastJumpTime) < 0.32 {
            isFlying.toggle(); velY = 0
        } else if !isFlying && abs(velY) < 0.001 {
            velY = 0.22
        }
        lastJumpTime = now
    }
    
    func tickPhysics() {
        let forward = -joyY, right = joyX
        let speed: Float = isFlying ? 0.16 : (isSneaking ? 0.05 : 0.11)
        let dx = (-sin(yaw) * forward + cos(yaw) * right) * speed
        let dz = (-cos(yaw) * forward - sin(yaw) * right) * speed
        
        let nextX = playerPos.x + dx, nextZ = playerPos.z + dz
        let footY = Int(floor(playerPos.y - 1.4))
        if worldData["\(Int(round(nextX)))_\(footY + 1)_\(Int(round(playerPos.z)))"] == nil { playerPos.x = nextX }
        if worldData["\(Int(round(playerPos.x)))_\(footY + 1)_\(Int(round(nextZ)))"] == nil { playerPos.z = nextZ }
        
        if isFlying {
            let targetVelY: Float = holdingUp ? 0.14 : (holdingDown ? -0.14 : 0)
            velY += (targetVelY - velY) * 0.25
            playerPos.y += velY
        } else {
            velY -= 0.014; playerPos.y += velY
            let gx = Int(round(playerPos.x)), gz = Int(round(playerPos.z))
            var groundTop: Float = -50
            for y in -15...25 where worldData["\(gx)_\(y)_\(gz)"] != nil { groundTop = max(groundTop, Float(y) + 0.5) }
            let eyeHeight: Float = isSneaking ? 1.25 : 1.65
            if playerPos.y - eyeHeight <= groundTop { playerPos.y = groundTop + eyeHeight; velY = 0 }
        }
        cameraNode.position = playerPos
    }
    
    func look(dx: Float, dy: Float) {
        yaw -= dx * 0.007
        pitch = max(-1.4, min(1.4, pitch - dy * 0.007))
        cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)
    }
}
struct CraftGameView: View {
    let flatWorld: Bool, seed: Int, onExit: () -> Void
    @StateObject private var ctrl = CraftController()
    @State private var currentBlock: BlockType = .grass
    @State private var stickOffset: CGSize = .zero
    
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.016)) { tl in
            ZStack {
                WorldViewRepresentable(
                    scene: ctrl.scene,
                    cameraNode: ctrl.cameraNode,
                    onTap: { pt in interactFromScreen(pt, place: true) },
                    onHoldTick: { pt in interactFromScreen(pt, place: false) },
                    onPan: { dx, dy in ctrl.look(dx: Float(dx), dy: Float(dy)) }
                ).ignoresSafeArea()
                
                VStack {
                    HStack {
                        Button(action: onExit) {
                            Image(systemName: "pause.fill")
                                .foregroundColor(.white).frame(width: 40, height: 40)
                                .background(.ultraThinMaterial).cornerRadius(12)
                        }
                        if ctrl.isFlying {
                            Image(systemName: "airplane")
                                .foregroundColor(.cyan).padding(10)
                                .background(.ultraThinMaterial).cornerRadius(12)
                        }
                        Spacer()
                    }.padding(.horizontal, 20).padding(.top, 14)
                    
                    Spacer()
                    
                    HStack(alignment: .bottom) {
                        ZStack {
                            Circle().fill(.ultraThinMaterial).frame(width: 108, height: 108)
                            Circle().stroke(Color.white.opacity(0.25), lineWidth: 1.5).frame(width: 108, height: 108)
                            Circle().fill(Color.white.opacity(0.85)).frame(width: 42, height: 42).offset(stickOffset)
                        }
                        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                            let maxR: CGFloat = 34
                            let dx = max(-maxR, min(maxR, v.translation.width))
                            let dy = max(-maxR, min(maxR, v.translation.height))
                            stickOffset = CGSize(width: dx, height: dy)
                            ctrl.joyX = Float(dx / maxR); ctrl.joyY = Float(dy / maxR)
                        }.onEnded { _ in stickOffset = .zero; ctrl.joyX = 0; ctrl.joyY = 0 })
                        
                        Spacer()
                        
                        HStack(spacing: 6) {
                            ForEach(BlockType.allCases, id: \.self) { b in
                                Button(action: { currentBlock = b; ctrl.selectedBlock = b }) {
                                    VStack(spacing: 4) {
                                        RoundedRectangle(cornerRadius: 6).fill(b.swiftColor).frame(width: 24, height: 24)
                                        Text(b.title).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundColor(.white)
                                    }
                                    .frame(width: 48, height: 52)
                                    .background(currentBlock == b ? Color.white.opacity(0.25) : Color.clear)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(currentBlock == b ? Color.white : Color.clear, lineWidth: 2))
                                    .cornerRadius(10)
                                }
                            }
                        }
                        .padding(6).background(.ultraThinMaterial).cornerRadius(14)
                        
                        Spacer()
                        
                        VStack(spacing: 12) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                                .frame(width: 54, height: 54).background(.ultraThinMaterial).clipShape(Circle())
                                .overlay(Circle().stroke(ctrl.isFlying ? Color.cyan : Color.white.opacity(0.25), lineWidth: 2))
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { _ in
                                            if !ctrl.holdingUp { ctrl.holdingUp = true; ctrl.pressJump() }
                                        }
                                        .onEnded { _ in ctrl.holdingUp = false }
                                )
                            
                            Image(systemName: "arrow.down")
                                .font(.system(size: 20, weight: .bold)).foregroundColor(ctrl.isSneaking ? .yellow : .white)
                                .frame(width: 54, height: 54).background(.ultraThinMaterial).clipShape(Circle())
                                .overlay(Circle().stroke(ctrl.isSneaking ? Color.yellow : Color.white.opacity(0.25), lineWidth: 2))
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { _ in
                                            if !ctrl.holdingDown {
                                                ctrl.holdingDown = true
                                                if !ctrl.isFlying { ctrl.isSneaking.toggle() }
                                            }
                                        }
                                        .onEnded { _ in ctrl.holdingDown = false }
                                )
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 14)
                }
            }
            .onChange(of: tl.date) { _, _ in ctrl.tickPhysics() }
        }
        .onAppear { ctrl.buildWorld(flat: flatWorld, seed: seed) }
    }
    
    func interactFromScreen(_ pt: CGPoint, place: Bool) {
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootView = windowScene.windows.first?.rootViewController?.view {
            func findSCNView(_ v: UIView) -> SCNView? {
                if let s = v as? SCNView { return s }
                for sub in v.subviews { if let found = findSCNView(sub) { return found } }
                return nil
            }
            ctrl.handleWorldTouch(at: pt, in: findSCNView(rootView), place: place)
        }
    }
}
