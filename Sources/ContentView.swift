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
            Color(red: 0.28, green: 0.68, blue: 0.30),
            Color(red: 0.54, green: 0.37, blue: 0.23),
            Color(red: 0.50, green: 0.53, blue: 0.58),
            Color(red: 0.66, green: 0.46, blue: 0.25),
            Color(red: 0.20, green: 0.78, blue: 0.92),
            Color(red: 0.16, green: 0.50, blue: 0.20)
        ][rawValue]
    }
    var rgb: (Float, Float, Float) {
        switch self {
        case .grass: return (0.28, 0.68, 0.30)
        case .dirt: return (0.54, 0.37, 0.23)
        case .stone: return (0.50, 0.53, 0.58)
        case .wood: return (0.66, 0.46, 0.25)
        case .diamond: return (0.20, 0.78, 0.92)
        case .leaves: return (0.16, 0.50, 0.20)
        }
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
                        Text("Chunk Engine 31×31 • Сид #\(worldSeed)").font(.system(.subheadline, design: .rounded)).foregroundColor(.white.opacity(0.55))
                    }
                    HStack(spacing: 12) {
                        Button(action: { flatWorld.toggle() }) {
                            Label(flatWorld ? "Плоский мир" : "Обычный мир", systemImage: flatWorld ? "square.split.1x2" : "mountain.2.fill")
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
        hold.minimumPressDuration = 0.25
        hold.allowableMovement = 12
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        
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
                holdTimer?.invalidate(); holdTimer = nil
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
    let chunkNode = SCNNode()
    var yaw: Float = 0, pitch: Float = -0.3
    var selectedBlock: BlockType = .grass
    var worldData: [String: BlockType] = [:]
    
    var playerPos = SCNVector3(0, 10, 10)
    var velY: Float = 0
    @Published var isFlying = false
    @Published var isSneaking = false
    var holdingUp = false, holdingDown = false
    var lastJumpTime: Date = .distantPast
    var joyX: Float = 0, joyY: Float = 0
    var isReady = false
    
    func buildWorld(flat: Bool, seed: Int) {
        isReady = false
        scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
        worldData.removeAll()
        
        cameraNode.camera = SCNCamera(); cameraNode.camera?.zNear = 0.1
        scene.rootNode.addChildNode(cameraNode)
        scene.rootNode.addChildNode(chunkNode)
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 900
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0); scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 450
        scene.rootNode.addChildNode(amb)

        
        let s = Double(seed)
        // Огромный мир 31x31 блок (-15...15)
        for x in -15...15 {
            for z in -15...15 {
                let n1 = sin(Double(x) * 0.22 + s) * cos(Double(z) * 0.22 - s)
                let n2 = sin(Double(x + z) * 0.14 + s * 0.7)
                let h = flat ? 0 : max(-2, Int((n1 + n2) * 3.5))
                for y in -3...h {
                    worldData["\(x)_\(y)_\(z)"] = (y == h) ? .grass : (y >= h - 1 ? .dirt : .stone)
                }
                let treeNoise = abs(sin(Double(x) * 12.9898 + Double(z) * 78.233 + s) * 43758.5453)
                let randVal = treeNoise - floor(treeNoise)
                if !flat && abs(x) < 12 && abs(z) < 12 && randVal < 0.035 && worldData["\(x - 1)_\(h + 1)_\(z)"] == nil && worldData["\(x)_\(h + 1)_\(z - 1)"] == nil {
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
        rebuildChunkMesh()
        playerPos = SCNVector3(0, 10, 10); velY = 0; isFlying = false
        isReady = true
    }
        func rebuildChunkMesh() {
        chunkNode.childNodes.forEach { $0.removeFromParentNode() }
        
        let faces: [(dx: Int, dy: Int, dz: Int, norm: SCNVector3, corners: [(Float, Float, Float)])] = [
            (0, 1, 0, SCNVector3(0,1,0), [(-0.5,0.5,0.5), (0.5,0.5,0.5), (0.5,0.5,-0.5), (-0.5,0.5,-0.5)]),
            (0, -1, 0, SCNVector3(0,-1,0), [(-0.5,-0.5,-0.5), (0.5,-0.5,-0.5), (0.5,-0.5,0.5), (-0.5,-0.5,0.5)]),
            (0, 0, 1, SCNVector3(0,0,1), [(-0.5,-0.5,0.5), (0.5,-0.5,0.5), (0.5,0.5,0.5), (-0.5,0.5,0.5)]),
            (0, 0, -1, SCNVector3(0,0,-1), [(0.5,-0.5,-0.5), (-0.5,-0.5,-0.5), (-0.5,0.5,-0.5), (0.5,0.5,-0.5)]),
            (1, 0, 0, SCNVector3(1,0,0), [(0.5,-0.5,0.5), (0.5,-0.5,-0.5), (0.5,0.5,-0.5), (0.5,0.5,0.5)]),
            (-1, 0, 0, SCNVector3(-1,0,0), [(-0.5,-0.5,-0.5), (-0.5,-0.5,0.5), (-0.5,0.5,0.5), (-0.5,0.5,-0.5)])
        ]
        
        for blockType in BlockType.allCases {
            var verts: [SCNVector3] = []
            var norms: [SCNVector3] = []
            var indices: [Int32] = []
            
            for (key, type) in worldData where type == blockType {
                let p = key.split(separator: "_").compactMap { Int($0) }
                guard p.count == 3 else { continue }
                let x = p[0], y = p[1], z = p[2]
                
                for f in faces where worldData["\(x + f.dx)_\(y + f.dy)_\(z + f.dz)"] == nil {
                    let base = Int32(verts.count)
                    for c in f.corners {
                        verts.append(SCNVector3(Float(x) + c.0, Float(y) + c.1, Float(z) + c.2))
                        norms.append(f.norm)
                    }
                    indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
                }
            }
            
            guard !verts.isEmpty else { continue }
            let geo = SCNGeometry(
                sources: [SCNGeometrySource(vertices: verts), SCNGeometrySource(normals: norms)],
                elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
            )
            let mat = SCNMaterial()
            mat.diffuse.contents = blockType.uiColor
            geo.materials = [mat]
            
            let subNode = SCNNode(geometry: geo)
            chunkNode.addChildNode(subNode)
        }
    }
    
    func handleWorldTouch(at point: CGPoint, in scnView: SCNView?, place: Bool) {
        guard let view = scnView else { return }
        let hits = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        guard let hit = hits.first else { return }
        let n = hit.worldNormal, w = hit.worldCoordinates
        if place {
            let bx = Int(round(w.x + n.x * 0.5)), by = Int(round(w.y + n.y * 0.5)), bz = Int(round(w.z + n.z * 0.5))
            if worldData["\(bx)_\(by)_\(bz)"] == nil {
                worldData["\(bx)_\(by)_\(bz)"] = selectedBlock
                rebuildChunkMesh()
            }
        } else {
            let bx = Int(round(w.x - n.x * 0.5)), by = Int(round(w.y - n.y * 0.5)), bz = Int(round(w.z - n.z * 0.5))
            if worldData.removeValue(forKey: "\(bx)_\(by)_\(bz)") != nil {
                rebuildChunkMesh()
            }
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
        if !isReady { return }
        let forward = -joyY, right = joyX
        let speed: Float = isFlying ? 0.18 : (isSneaking ? 0.05 : 0.12)
        let dx = (-sin(yaw) * forward + cos(yaw) * right) * speed
        let dz = (-cos(yaw) * forward - sin(yaw) * right) * speed
        
        let nextX = playerPos.x + dx, nextZ = playerPos.z + dz
        let footY = Int(floor(playerPos.y - 1.4))
        if worldData["\(Int(round(nextX)))_\(footY + 1)_\(Int(round(playerPos.z)))"] == nil { playerPos.x = nextX }
        if worldData["\(Int(round(playerPos.x)))_\(footY + 1)_\(Int(round(nextZ)))"] == nil { playerPos.z = nextZ }
        
        if isFlying {
            let targetVelY: Float = holdingUp ? 0.15 : (holdingDown ? -0.15 : 0)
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
