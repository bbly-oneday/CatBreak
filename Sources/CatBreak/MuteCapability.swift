import Foundation

/// 当前构建是否支持系统级「休息静音」
/// - DMG 版：支持（非沙盒，CoreAudio 可写 mute）
/// - App Store 版：不支持（沙盒无控制输出设备静音的 entitlement）
enum MuteCapability {
    static func muteOutputs(_ devices: [UInt32], read: (UInt32) -> Bool?,
                            mute: (UInt32) -> Bool) -> [UInt32: Bool] {
        var states: [UInt32: Bool] = [:]
        for id in devices {
            guard read(id) == false, mute(id) else { continue }
            states[id] = false
        }
        return states
    }
    static var isSupported: Bool {
        #if APPSTORE
        return false
        #else
        return true
        #endif
    }
}
