import SwiftUI
import SceneKit

@main
struct PocketCraftApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}

enum BlockType: Int, CaseIterable {
    case grass = 0, dirt, stone, wood, diamond
    
    var title: String {
        switch self {
        case .grass: return "Трава"
        case .dirt: return "Земля"
        case .stone: return "Камень"
        case .wood: return "Дерево"
        case .diamond: return "Алмаз"
        }
    }
    
    var color: UIColor {
        switch self {
        case .grass: return UIColor(red: 0.25, green: 0.72, blue: 0.25, alpha: 1)
        case .dirt: return UIColor(red: 0.55, green: 0.36, blue: 0.20, alpha: 1)
        case .stone: return UIColor(red: 0.50, green: 0.52, blue: 0.55, alpha: 1)
        case .wood: return UIColor(red: 0.65, green: 0.45, blue: 0.22, alpha: 1)
        case .diamond: return UIColor(red: 0.15, green: 0.85, blue: 0.95, alpha: 1)
        }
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
                LinearGradient(colors: [Color(red: 0.12, green: 0.25, blue: 0.15), .black], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                
                VStack(spacing: 18) {
                    Text("🟩 POCKET CRAFT 3D")
                        .font(.system(.largeTitle, design: .monospaced))
                        .bold()
                        .foregroundColor(.green)
                    
                    Text("Прототип песочницы • Seed: #\(worldSeed)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.gray)
                    
                    HStack(spacing: 16) {
                        Button(flatWorld ? "Мир: Плоский" : "Мир: Холмы") {
                            flatWorld.toggle()
                        }
                        .font(.system(.subheadline, design: .monospaced))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.12))
                        .cornerRadius(10)
                        
                        Button("Новый Сид") {
                            worldSeed = Int.random(in: 1000...9999)
                        }
                        .font(.system(.subheadline, design: .monospaced))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.12))
                        .cornerRadius(10)
                    }
                    
                    Button("ИГРАТЬ В МИР") {
                        inGame = true
                    }
                    .font(.system(.headline, design: .monospaced))
                    .bold()
                    .foregroundColor(.black)
                    .padding(.horizontal, 44)
                    .padding(.vertical, 14)
                    .background(Color.green)
                    .cornerRadius(12)
                }
            }
        }
    }
}
class CraftController: ObservableObject {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    var yaw: Float = 0
    var pitch: Float = -0.3
    var selectedBlock: BlockType = .grass
    
    func buildWorld(flat: Bool, seed: Int) {
        scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
        scene.background.contents = UIColor(red: 0.45, green: 0.72, blue: 0.98, alpha: 1)
        
        let lightNode = SCNNode()
        lightNode.light = SCNLight()
        lightNode.light?.type = .directional
        lightNode.light?.intensity = 1000
        lightNode.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
        scene.rootNode.addChildNode(lightNode)
        
        let ambNode = SCNNode()
        ambNode.light = SCNLight()
        ambNode.light?.type = .ambient
        ambNode.light?.intensity = 450
        scene.rootNode.addChildNode(ambNode)
        
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.1
        cameraNode.position = SCNVector3(0, 4.5, 8)
        scene.rootNode.addChildNode(cameraNode)
        
        for x in -7...7 {
            for z in -7...7 {
                let h = flat ? 0 : Int((sin(Double(x + seed) * 0.45) + cos(Double(z - seed) * 0.45)) * 1.6)
                for y in -1...h {
                    let type: BlockType = (y == h) ? .grass : (y == h - 1 ? .dirt : .stone)
                    addBlock(x: x, y: y, z: z, type: type)
                }
            }
        }
    }
    
    func addBlock(x: Int, y: Int, z: Int, type: BlockType) {
        let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.02)
        let mat = SCNMaterial()
        mat.diffuse.contents = type.color
        box.materials = [mat]
        let node = SCNNode(geometry: box)
        node.position = SCNVector3(Float(x), Float(y), Float(z))
        node.name = "block"
        scene.rootNode.addChildNode(node)
    }
    
    func move(forward: Float, right: Float, up: Float) {
        let dx = -sin(yaw) * forward + cos(yaw) * right
        let dz = -cos(yaw) * forward - sin(yaw) * right
        cameraNode.position.x += dx * 0.6
        cameraNode.position.z += dz * 0.6
        cameraNode.position.y += up * 0.6
    }
    
    func look(dx: Float, dy: Float) {
        yaw -= dx * 0.008
        pitch = max(-1.4, min(1.4, pitch - dy * 0.008))
        cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)
    }
    
    func interact(place: Bool) {
        let dir = SCNVector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
        let start = cameraNode.position
        let end = SCNVector3(start.x + dir.x * 8, start.y + dir.y * 8, start.z + dir.z * 8)
        let hits = scene.rootNode.hitTestWithSegment(from: start, to: end, options: nil)
        guard let hit = hits.first(where: { $0.node.name == "block" }) else { return }
        if place {
            let p = hit.node.position
            let n = hit.localNormal
            addBlock(x: Int(round(p.x + n.x)), y: Int(round(p.y + n.y)), z: Int(round(p.z + n.z)), type: selectedBlock)
        } else {
            hit.node.removeFromParentNode()
        }
    }
}

struct CraftGameView: View {
    let flatWorld: Bool
    let seed: Int
    let onExit: () -> Void
    @StateObject private var ctrl = CraftController()
    @State private var currentBlock: BlockType = .grass
    @State private var lastDrag: CGSize = .zero
    
    var body: some View {
        ZStack {
            SceneView(scene: ctrl.scene, pointOfView: ctrl.cameraNode, options: [])
                .ignoresSafeArea()
                .gesture(DragGesture().onChanged { v in
                    ctrl.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                    lastDrag = v.translation
                }.onEnded { _ in lastDrag = .zero })
            
            Circle().stroke(Color.white.opacity(0.8), lineWidth: 2).frame(width: 14, height: 14)
            
            VStack {
                HStack {
                    Button("Меню") { onExit() }
                        .padding(8).background(Color.black.opacity(0.6)).cornerRadius(8)
                    Spacer()
                    HStack(spacing: 8) {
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
                    VStack(spacing: 6) {
                        Button("▲") { ctrl.move(forward: 1, right: 0, up: 0) }.frame(width: 44, height: 44).background(Color.black.opacity(0.6)).cornerRadius(8)
                        HStack(spacing: 6) {
                            Button("◀") { ctrl.move(forward: 0, right: -1, up: 0) }.frame(width: 44, height: 44).background(Color.black.opacity(0.6)).cornerRadius(8)
                            Button("▼") { ctrl.move(forward: -1, right: 0, up: 0) }.frame(width: 44, height: 44).background(Color.black.opacity(0.6)).cornerRadius(8)
                            Button("▶") { ctrl.move(forward: 0, right: 1, up: 0) }.frame(width: 44, height: 44).background(Color.black.opacity(0.6)).cornerRadius(8)
                        }
                    }
                    Spacer()
                    VStack(spacing: 8) {
                        Button("Вверх") { ctrl.move(forward: 0, right: 0, up: 1) }.padding(10).background(Color.black.opacity(0.6)).cornerRadius(8)
                        Button("Вниз") { ctrl.move(forward: 0, right: 0, up: -1) }.padding(10).background(Color.black.opacity(0.6)).cornerRadius(8)
                    }
                    HStack(spacing: 12) {
                        Button("ЛОМАТЬ") { ctrl.interact(place: false) }
                            .bold().padding().background(Color.red.opacity(0.85)).foregroundColor(.white).cornerRadius(12)
                        Button("СТАВИТЬ") { ctrl.interact(place: true) }
                            .bold().padding().background(Color.green.opacity(0.85)).foregroundColor(.black).cornerRadius(12)
                    }
                }.padding()
            }
        }
        .onAppear { ctrl.buildWorld(flat: flatWorld, seed: seed) }
    }
}
