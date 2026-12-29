import CoreGraphics
import simd

/// Blender stores each actor in local coordinates. The camera can turn
/// independently of the baked animation, including during a held pose.
struct CrowdModel {
    let role: Spectator
    let variant: Int
    let style: CrowdStyle

    private func view(pitch: Float, yaw: Float) -> simd_quatf {
        simd_quatf(angle: pitch, axis: SIMD3(1,0,0)) * simd_quatf(angle: yaw, axis: SIMD3(0,1,0))
    }

    func image(frame: Int, angle: Float = 0, resolution: Int? = nil) -> CGImage {
        let sway = sin(Float(frame)*0.92) * 0.14
        let glass = style == .aero
        let camera: simd_quatf
        switch role {
        case .dog: camera = view(pitch: 0.17, yaw: angle - 0.52 + sway)
        case .mecha: camera = view(pitch: 0.14, yaw: angle - 0.32 + sway*0.5)
        case .buddha, .trump: camera = view(pitch: 0.09, yaw: angle + 0.15 + sway*0.5)
        case .dragon: camera = view(pitch: 0, yaw: angle)
        default: camera = view(pitch: glass ? 0.09 : 0.26, yaw: angle + (glass ? 0.29 : 0.46) + sway)
        }
        let unit = resolution ?? (role == .dragon ? 5 : max(8,role.pitch))
        let key = SIMD4<UInt8>(UInt8(style.rawValue), UInt8(role.rawValue), UInt8(variant), UInt8(frame))
        let scale: Float = !glass && role != .dragon && role != .mecha ? 0.9 : 1
        return CrowdRenderer.shared.render(key, view: camera, scale: scale, canvas: role.canvas(variant), pitch: unit)
    }

    func bow(frame: Int) -> CGImage {
        // The angel's bow has a separate five-pose track for the duel.
        let key = SIMD4<UInt8>(UInt8(style.rawValue), 81, 0, UInt8(frame))
        return CrowdRenderer.shared.render(key, view: view(pitch: 0.1, yaw: -0.13), scale: 1,
                                           canvas: (17,13), pitch: 6)
    }
}
