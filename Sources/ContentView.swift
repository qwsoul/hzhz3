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
