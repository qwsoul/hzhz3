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
    case grass = 0, dirt, stone, wood, diamond
    var title: String { ["Трава", "Земля", "Камень", "Дерево", "Алмаз"][rawValue] }
    var color: UIColor {
        [
            UIColor(red: 0.25, green: 0.72, blue: 0.25, alpha: 1),
            UIColor(red: 0.55, green: 0.36, blue: 0.20, alpha: 1),
            UIColor(red: 0.50, green: 0.52, blue: 0.55, alpha: 1),
            UIColor(red: 0.65, green: 0.45, blue: 0.22, alpha: 1),
            UIColor(red: 0.15, green: 0.85, blue: 0.95, alpha: 1)
        ][rawValue]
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
                LinearGradient(colors: [Color(red: 0.12, green: 0.25, blue: 0.15), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                VStack(spacing: 18) {
                    Text("🟩 POCKET CRAFT 3D").font(.system(.largeTitle, design: .monospaced)).bold().foregroundColor(.green)
                    Text("v2.0 • Плавный стик + Двойной прыжок • Seed: #\(worldSeed)").font(.system(.caption, design: .monospaced)).foregroundColor(.gray)
                    HStack(spacing: 16) {
                        Button(flatWorld ? "Мир: Плоский" : "Мир: Горы") { flatWorld.toggle() }
                            .font(.system(.subheadline, design: .monospaced)).padding(.horizontal, 18).padding(.vertical, 10).background(Color.white.opacity(0.12)).cornerRadius(10)
                        Button("Новый Сид") { worldSeed = Int.random(in: 1000...9999) }
                            .font(.system(.subheadline, design: .monospaced)).padding(.horizontal, 18).padding(.vertical, 10).background(Color.white.opacity(0.12)).cornerRadius(10)
                    }
                    Button("ИГРАТЬ В МИР") { inGame = true }
                        .font(.system(.headline, design: .monospaced)).bold().foregroundColor(.black).padding(.horizontal, 44).padding(.vertical, 14).background(Color.green).cornerRadius(12)
                }
            }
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
    
    var playerPos = SCNVector3(0, 6, 6)
    var velY: Float = 0
    var isFlying = false
    var isSneaking = false
    var lastJumpTime: Date = .distantPast
    var joyX: Float = 0, joyY: Float = 0
    
    func buildWorld(flat: Bool, seed: Int) {
        scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
        blocksMap.removeAll()
        scene.background.contents = UIColor(red: 0.45, green: 0.72, blue: 0.98, alpha: 1)
        
        for b in BlockType.allCases {
            let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)
            let mat = SCNMaterial(); mat.diffuse.contents = b.color
            box.materials = [mat]
            boxCache[b] = box
        }
        
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 1000
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0); scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 450
        scene.rootNode.addChildNode(amb)
        
        cameraNode.camera = SCNCamera(); cameraNode.camera?.zNear = 0.1
        scene.rootNode.addChildNode(cameraNode)
        
        for x in -10...10 {
            for z in -10...10 {
                let h = flat ? 0 : Int((sin(Double(x + seed) * 0.35) + cos(Double(z - seed) * 0.35)) * 2.2)
                for y in -2...h {
                    addBlock(x: x, y: y, z: z, type: y == h ? .grass : (y == h - 1 ? .dirt : .stone))
                }
            }
        }
        playerPos = SCNVector3(0, 6, 6); velY = 0; isFlying = false
    }
    
    func addBlock(x: Int, y: Int, z: Int, type: BlockType) {
        let key = "\(x)_\(y)_\(z)"
        if blocksMap[key] != nil { return }
        let node = SCNNode(geometry: boxCache[type])
        node.position = SCNVector3(Float(x), Float(y), Float(z))
        node.name = key
        scene.rootNode.addChildNode(node)
        blocksMap[key] = node
    }
    
    func pressJump() {
        let now = Date()
        if now.timeIntervalSince(lastJumpTime) < 0.32 {
            isFlying.toggle(); velY = 0
        } else if isFlying {
            velY = 0.18
        } else if abs(velY) < 0.001 {
            velY = 0.24
        }
        lastJumpTime = now
    }
    
    func tickPhysics() {
        let forward = -joyY, right = joyX
        let speed: Float = isFlying ? 0.18 : (isSneaking ? 0.06 : 0.12)
        let dx = (-sin(yaw) * forward + cos(yaw) * right) * speed
        let dz = (-cos(yaw) * forward - sin(yaw) * right) * speed
        
        let nextX = playerPos.x + dx, nextZ = playerPos.z + dz
        let footY = Int(floor(playerPos.y - 1.4))
        if blocksMap["\(Int(round(nextX)))_\(footY + 1)_\(Int(round(playerPos.z)))"] == nil { playerPos.x = nextX }
        if blocksMap["\(Int(round(playerPos.x)))_\(footY + 1)_\(Int(round(nextZ)))"] == nil { playerPos.z = nextZ }
        
        if isFlying {
            playerPos.y += velY
            velY *= 0.85
        } else {
            velY -= 0.014
            playerPos.y += velY
            let gx = Int(round(playerPos.x)), gz = Int(round(playerPos.z))
            var groundTop: Float = -50
            for y in -10...15 where blocksMap["\(gx)_\(y)_\(gz)"] != nil {
                groundTop = max(groundTop, Float(y) + 0.5)
            }
            let eyeHeight: Float = isSneaking ? 1.25 : 1.65
            if playerPos.y - eyeHeight <= groundTop {
                playerPos.y = groundTop + eyeHeight
                velY = 0
            }
        }
        cameraNode.position = playerPos
    }
    
    func look(dx: Float, dy: Float) {
        yaw -= dx * 0.007
        pitch = max(-1.4, min(1.4, pitch - dy * 0.007))
        cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)
    }
    
    func interact(place: Bool) {
        let dir = SCNVector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
        let end = SCNVector3(playerPos.x + dir.x * 7, playerPos.y + dir.y * 7, playerPos.z + dir.z * 7)
        guard let hit = scene.rootNode.hitTestWithSegment(from: playerPos, to: end, options: nil).first(where: { $0.node.name != nil }) else { return }
        if place {
            let p = hit.node.position, n = hit.localNormal
            addBlock(x: Int(round(p.x + n.x)), y: Int(round(p.y + n.y)), z: Int(round(p.z + n.z)), type: selectedBlock)
        } else if let name = hit.node.name {
            hit.node.removeFromParentNode()
            blocksMap.removeValue(forKey: name)
        }
    }
}

struct CraftGameView: View {
    let flatWorld: Bool, seed: Int, onExit: () -> Void
    @StateObject private var ctrl = CraftController()
    @State private var currentBlock: BlockType = .grass
    @State private var lastDrag: CGSize = .zero
    @State private var stickOffset: CGSize = .zero
    
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.016)) { tl in
            ZStack {
                SceneView(scene: ctrl.scene, pointOfView: ctrl.cameraNode, options: []).ignoresSafeArea()
                    .gesture(DragGesture().onChanged { v in
                        ctrl.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                        lastDrag = v.translation
                    }.onEnded { _ in lastDrag = .zero })
                
                Circle().stroke(Color.white.opacity(0.8), lineWidth: 2).frame(width: 12, height: 12)
                
                VStack {
                    HStack {
                        Button("Меню") { onExit() }.padding(8).background(Color.black.opacity(0.6)).cornerRadius(8)
                        if ctrl.isFlying { Text("✈️ ПОЛЕТ").font(.caption).bold().padding(6).background(Color.cyan.opacity(0.7)).foregroundColor(.black).cornerRadius(6) }
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(BlockType.allCases, id: \.self) { b in
                                Button(b.title) { currentBlock = b; ctrl.selectedBlock = b }
                                    .font(.caption).padding(8)
                                    .background(currentBlock == b ? Color.green : Color.black.opacity(0.6))
                                    .foregroundColor(currentBlock == b ? .black : .white).cornerRadius(8)
                            }
                        }
                    }.padding(.horizontal).padding(.top, 12)
                    
                    Spacer()
                    
                    HStack(alignment: .bottom) {
                        // Плавный виртуальный стик
                        ZStack {
                            Circle().fill(Color.white.opacity(0.15)).frame(width: 110, height: 110)
                            Circle().fill(Color.green.opacity(0.8)).frame(width: 44, height: 44).offset(stickOffset)
                        }
                        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                            let maxR: CGFloat = 35
                            let dx = max(-maxR, min(maxR, v.translation.width))
                            let dy = max(-maxR, min(maxR, v.translation.height))
                            stickOffset = CGSize(width: dx, height: dy)
                            ctrl.joyX = Float(dx / maxR); ctrl.joyY = Float(dy / maxR)
                        }.onEnded { _ in
                            stickOffset = .zero; ctrl.joyX = 0; ctrl.joyY = 0
                        })
                        
                        Spacer()
                        
                        VStack(spacing: 10) {
                            HStack(spacing: 10) {
                                Button("ЛОМАТЬ") { ctrl.interact(place: false) }.bold().padding(12).background(Color.red.opacity(0.85)).foregroundColor(.white).cornerRadius(10)
                                Button("СТАВИТЬ") { ctrl.interact(place: true) }.bold().padding(12).background(Color.green.opacity(0.85)).foregroundColor(.black).cornerRadius(10)
                            }
                            HStack(spacing: 10) {
                                Button(ctrl.isFlying ? "ВНИЗ (SHIFT)" : "SHIFT") {
                                    if ctrl.isFlying { ctrl.velY = -0.18 } else { ctrl.isSneaking.toggle() }
                                }
                                .font(.caption).bold().padding(12).background(ctrl.isSneaking ? Color.yellow : Color.black.opacity(0.7)).foregroundColor(ctrl.isSneaking ? .black : .white).cornerRadius(10)
                                
                                Button("ПРЫЖОК (x2 ПОЛЕТ)") { ctrl.pressJump() }
                                    .font(.caption).bold().padding(12).background(Color.cyan.opacity(0.85)).foregroundColor(.black).cornerRadius(10)
                            }
                        }
                    }.padding()
                }
            }
            .onChange(of: tl.date) { _, _ in ctrl.tickPhysics() }
        }
        .onAppear { ctrl.buildWorld(flat: flatWorld, seed: seed) }
    }
}
