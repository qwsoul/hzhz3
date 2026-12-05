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
    case grass = 0, dirt, stone, wood, leaves, sand, water, diamond
    
    var title: String { ["Трава", "Земля", "Камень", "Дерево", "Листва", "Песок", "Вода", "Алмаз"][rawValue] }
    
    var swiftColor: Color {
        [
            Color(red: 0.28, green: 0.68, blue: 0.30),
            Color(red: 0.54, green: 0.37, blue: 0.23),
            Color(red: 0.50, green: 0.53, blue: 0.58),
            Color(red: 0.62, green: 0.43, blue: 0.22),
            Color(red: 0.16, green: 0.52, blue: 0.20),
            Color(red: 0.88, green: 0.82, blue: 0.55),
            Color(red: 0.18, green: 0.52, blue: 0.90),
            Color(red: 0.20, green: 0.82, blue: 0.94)
        ][rawValue]
    }
    
    func makePixelTexture() -> UIImage {
        let size = 16
        UIGraphicsBeginImageContextWithOptions(CGSize(width: size, height: size), true, 1.0)
        guard let ctx = UIGraphicsGetCurrentContext() else { return UIImage() }
        
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(swiftColor).getRed(&r, green: &g, blue: &b, alpha: &a)
        
        for x in 0..<size {
            for y in 0..<size {
                let n = sin(Double(x * 17 + y * 31 + rawValue * 13)) * 43758.5453
                let frac = CGFloat(n - floor(n))
                let delta = (frac - 0.5) * (self == .water ? 0.08 : 0.18)
                
                var pr = max(0, min(1, r + delta))
                var pg = max(0, min(1, g + delta))
                var pb = max(0, min(1, b + delta))
                
                if self == .diamond && (x > 4 && x < 11 && y > 4 && y < 11 && (x + y) % 2 == 0) {
                    pr = 0.85; pg = 0.98; pb = 1.0
                } else if self == .wood && x % 4 == 0 {
                    pr *= 0.82; pg *= 0.82; pb *= 0.82
                }
                
                ctx.setFillColor(UIColor(red: pr, green: pg, blue: pb, alpha: 1.0).cgColor)
                ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        let img = UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
        UIGraphicsEndImageContext()
        return img
    }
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
                        Text("Infinite Chunks + Пиксельные текстуры • Сид #\(worldSeed)").font(.system(.subheadline, design: .rounded)).foregroundColor(.white.opacity(0.55))
                    }
                    HStack(spacing: 12) {
                        Button(action: { flatWorld.toggle() }) {
                            Label(flatWorld ? "Бесконечный плоский" : "Обычный мир", systemImage: flatWorld ? "square.split.1x2" : "mountain.2.fill")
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

struct ChunkCoord: Hashable {
    let cx: Int
    let cz: Int
}

class CraftController: ObservableObject {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    var yaw: Float = 0, pitch: Float = -0.3
    var selectedBlock: BlockType = .grass
    
    var materialsCache: [BlockType: SCNMaterial] = [:]
    var worldData: [String: BlockType] = [:]
    var loadedChunks: [ChunkCoord: SCNNode] = [:]
    var generatedChunks: Set<ChunkCoord> = []
    
    var isFlatWorld = false
    var currentSeed = 1000
    var lastChunkCoord = ChunkCoord(cx: 99999, cz: 99999)
    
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
        isFlatWorld = flat
        currentSeed = seed
        scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
        worldData.removeAll()
        loadedChunks.removeAll()
        generatedChunks.removeAll()
        lastChunkCoord = ChunkCoord(cx: 99999, cz: 99999)
        
        for b in BlockType.allCases {
            let mat = SCNMaterial()
            mat.diffuse.contents = b.makePixelTexture()
            mat.diffuse.magnificationFilter = .nearest
            mat.diffuse.minificationFilter = .nearest
            materialsCache[b] = mat
        }
        
        cameraNode.camera = SCNCamera(); cameraNode.camera?.zNear = 0.1
        scene.rootNode.addChildNode(cameraNode)
        
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 900
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0); scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 450
        scene.rootNode.addChildNode(amb)
        
        playerPos = SCNVector3(0, 10, 10); velY = 0; isFlying = false
        updateChunksAroundPlayer(force: true)
        isReady = true
    }
    func chunkFor(x: Int, z: Int) -> ChunkCoord {
        ChunkCoord(cx: Int(floor(Double(x) / 16.0)), cz: Int(floor(Double(z) / 16.0)))
    }
    
    var isBuildingChunk = false
    func updateChunksAroundPlayer(force: Bool = false) {
        if isBuildingChunk { return }
        let cur = chunkFor(x: Int(round(playerPos.x)), z: Int(round(playerPos.z)))
        
        var needed: Set<ChunkCoord> = []
        for dx in -1...1 {
            for dz in -1...1 {
                needed.insert(ChunkCoord(cx: cur.cx + dx, cz: cur.cz + dz))
            }
        }
        
        for (coord, node) in loadedChunks where !needed.contains(coord) {
            node.removeFromParentNode()
            loadedChunks.removeValue(forKey: coord)
        }
        
        if let nextCoord = needed.first(where: { loadedChunks[$0] == nil }) {
            isBuildingChunk = true
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.generateChunkDataIfNeeded(nextCoord)
                let node = self.buildChunkNode(nextCoord)
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0
                self.scene.rootNode.addChildNode(node)
                SCNTransaction.commit()
                self.loadedChunks[nextCoord] = node
                self.isBuildingChunk = false
            }
        }
    }

    func generateChunkDataIfNeeded(_ coord: ChunkCoord) {
        if generatedChunks.contains(coord) { return }
        generatedChunks.insert(coord)
        let s = Double(currentSeed % 1000)
        let startX = coord.cx * 16, startZ = coord.cz * 16
        
        let forestWave = sin(Double(coord.cx) * 0.9 + s) * cos(Double(coord.cz) * 0.9 - s)
        let hasForest = !isFlatWorld && (forestWave > 0.1)
        
        for lx in 0..<16 {
            for lz in 0..<16 {
                let x = startX + lx, z = startZ + lz
                if isFlatWorld {
                    worldData["\(x)_0_\(z)"] = .grass
                    worldData["\(x)_-1_\(z)"] = .dirt
                    continue
                }
                
                let n1 = sin(Double(x) * 0.14 + s) * cos(Double(z) * 0.14 - s)
                let n2 = sin(Double(x + z) * 0.08 + s * 0.5)
                let h = max(-2, min(8, Int((n1 + n2) * 3.8)))
                
                if h <= -1 {
                    for y in -2...h { worldData["\(x)_\(y)_\(z)"] = (y == h) ? .sand : .stone }
                    for wy in (h + 1)...(-1) { worldData["\(x)_\(wy)_\(z)"] = .water }
                } else {
                    for y in -2...h {
                        let topType: BlockType = (h == 0) ? .sand : .grass
                        worldData["\(x)_\(y)_\(z)"] = (y == h) ? topType : (y >= h - 1 ? .dirt : .stone)
                    }
                    
                    if hasForest && h >= 1 && lx > 2 && lx < 13 && lz > 2 && lz < 13 {
                        let tNoise = abs(sin(Double(x) * 12.9898 + Double(z) * 78.233 + s) * 43758.5453)
                        if (tNoise - floor(tNoise)) < 0.045 && worldData["\(x - 1)_\(h + 1)_\(z)"] == nil && worldData["\(x)_\(h + 1)_\(z - 1)"] == nil {
                            for ty in 1...3 { worldData["\(x)_\(h + ty)_\(z)"] = .wood }
                            for ox in -1...1 {
                                for oz in -1...1 { worldData["\(x + ox)_\(h + 4)_\(z + oz)"] = .leaves }
                            }
                            worldData["\(x)_\(h + 5)_\(z)"] = .leaves
                        }
                    }
                }
            }
        }
    }
    
    func buildChunkNode(_ coord: ChunkCoord) -> SCNNode {
        let container = SCNNode()
        let startX = coord.cx * 16, startZ = coord.cz * 16
        let faces: [(dx: Int, dy: Int, dz: Int, norm: SCNVector3, corners: [(Float, Float, Float)])] = [
            (0, 1, 0, SCNVector3(0,1,0), [(-0.5,0.5,0.5), (0.5,0.5,0.5), (0.5,0.5,-0.5), (-0.5,0.5,-0.5)]),
            (0, -1, 0, SCNVector3(0,-1,0), [(-0.5,-0.5,-0.5), (0.5,-0.5,-0.5), (0.5,-0.5,0.5), (-0.5,-0.5,0.5)]),
            (0, 0, 1, SCNVector3(0,0,1), [(-0.5,-0.5,0.5), (0.5,-0.5,0.5), (0.5,0.5,0.5), (-0.5,0.5,0.5)]),
            (0, 0, -1, SCNVector3(0,0,-1), [(0.5,-0.5,-0.5), (-0.5,-0.5,-0.5), (-0.5,0.5,-0.5), (0.5,0.5,-0.5)]),
            (1, 0, 0, SCNVector3(1,0,0), [(0.5,-0.5,0.5), (0.5,-0.5,-0.5), (0.5,0.5,-0.5), (0.5,0.5,0.5)]),
            (-1, 0, 0, SCNVector3(-1,0,0), [(-0.5,-0.5,-0.5), (-0.5,-0.5,0.5), (-0.5,0.5,0.5), (-0.5,0.5,-0.5)])
        ]
        let uvs = [CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 0)]
        
        for blockType in BlockType.allCases {
            var verts: [SCNVector3] = [], norms: [SCNVector3] = [], texs: [CGPoint] = [], indices: [Int32] = []
            for lx in 0..<16 {
                for lz in 0..<16 {
                    let x = startX + lx, z = startZ + lz
                    for y in -5...16 where worldData["\(x)_\(y)_\(z)"] == blockType {
                        for f in faces {
                            let neighbor = worldData["\(x + f.dx)_\(y + f.dy)_\(z + f.dz)"]
                            if neighbor == nil || (blockType != .water && neighbor == .water) {
                                let base = Int32(verts.count)
                                for (idx, c) in f.corners.enumerated() {
                                    verts.append(SCNVector3(Float(x) + c.0, Float(y) + c.1, Float(z) + c.2))
                                    norms.append(f.norm); texs.append(uvs[idx])
                                }
                                indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
                            }
                        }
                    }
                }
            }
            guard !verts.isEmpty else { continue }
            let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: verts), SCNGeometrySource(normals: norms), SCNGeometrySource(textureCoordinates: texs)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
            if let mat = materialsCache[blockType] { geo.materials = [mat] }
            container.addChildNode(SCNNode(geometry: geo))
        }
        return container
    }
    func rebuildSingleChunk(atX x: Int, z: Int) {
        let coord = chunkFor(x: x, z: z)
        loadedChunks[coord]?.removeFromParentNode()
        let node = buildChunkNode(coord)
        scene.rootNode.addChildNode(node)
        loadedChunks[coord] = node
    }
    
    func handleWorldTouch(at point: CGPoint, in scnView: SCNView?, place: Bool) {
        guard let view = scnView else { return }
        let hits = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        guard let hit = hits.first else { return }
        let n = hit.worldNormal, w = hit.worldCoordinates
        if place {
            let bx = Int(round(w.x + n.x * 0.5)), by = Int(round(w.y + n.y * 0.5)), bz = Int(round(w.z + n.z * 0.5))
            if worldData["\(bx)_\(by)_\(bz)"] == nil || worldData["\(bx)_\(by)_\(bz)"] == .water {
                worldData["\(bx)_\(by)_\(bz)"] = selectedBlock
                rebuildSingleChunk(atX: bx, z: bz)
            }
        } else {
            let bx = Int(round(w.x - n.x * 0.5)), by = Int(round(w.y - n.y * 0.5)), bz = Int(round(w.z - n.z * 0.5))
            if worldData.removeValue(forKey: "\(bx)_\(by)_\(bz)") != nil {
                rebuildSingleChunk(atX: bx, z: bz)
                if bx % 16 == 0 { rebuildSingleChunk(atX: bx - 1, z: bz) }
                if (bx + 1) % 16 == 0 { rebuildSingleChunk(atX: bx + 1, z: bz) }
                if bz % 16 == 0 { rebuildSingleChunk(atX: bx, z: bz - 1) }
                if (bz + 1) % 16 == 0 { rebuildSingleChunk(atX: bx, z: bz + 1) }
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
        let bX = worldData["\(Int(round(nextX)))_\(footY + 1)_\(Int(round(playerPos.z)))"]
        let bZ = worldData["\(Int(round(playerPos.x)))_\(footY + 1)_\(Int(round(nextZ)))"]
        if bX == nil || bX == .water { playerPos.x = nextX }
        if bZ == nil || bZ == .water { playerPos.z = nextZ }
        
        if isFlying {
            let targetVelY: Float = holdingUp ? 0.15 : (holdingDown ? -0.15 : 0)
            velY += (targetVelY - velY) * 0.25
            playerPos.y += velY
        } else {
            velY -= 0.014; playerPos.y += velY
            let gx = Int(round(playerPos.x)), gz = Int(round(playerPos.z))
            var groundTop: Float = -50
            for y in -10...25 {
                if let t = worldData["\(gx)_\(y)_\(gz)"], t != .water {
                    groundTop = max(groundTop, Float(y) + 0.5)
                }
            }
            let eyeHeight: Float = isSneaking ? 1.25 : 1.65
            if playerPos.y - eyeHeight <= groundTop { playerPos.y = groundTop + eyeHeight; velY = 0 }
        }
        cameraNode.position = playerPos
        updateChunksAroundPlayer()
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
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(BlockType.allCases, id: \.self) { b in
                                    Button(action: { currentBlock = b; ctrl.selectedBlock = b }) {
                                        VStack(spacing: 4) {
                                            Image(uiImage: b.makePixelTexture())
                                                .interpolation(.none)
                                                .resizable()
                                                .frame(width: 24, height: 24)
                                                .cornerRadius(5)
                                            Text(b.title).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundColor(.white)
                                        }
                                        .frame(width: 48, height: 52)
                                        .background(currentBlock == b ? Color.white.opacity(0.25) : Color.clear)
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(currentBlock == b ? Color.white : Color.clear, lineWidth: 2))
                                        .cornerRadius(10)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: 320)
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
