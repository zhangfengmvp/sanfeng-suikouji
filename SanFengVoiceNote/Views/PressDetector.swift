import SwiftUI
import UIKit

/// 零延迟按住检测：手指接触屏幕的瞬间（touchesBegan）立即回调，
/// 替代 SwiftUI DragGesture(minimumDistance: 0) 的手势判定延迟
/// （DragGesture 需要等手势识别器判定，按住不动时可能有明显延迟）。
/// touchesEnded / touchesCancelled 都会触发松手回调，不漏结束事件。
struct PressDetector: UIViewRepresentable {
    var onPress: () -> Void
    var onRelease: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false
        v.onPress = onPress
        v.onRelease = onRelease
        return v
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        uiView.onPress = onPress
        uiView.onRelease = onRelease
    }

    final class TouchView: UIView {
        var onPress: (() -> Void)?
        var onRelease: (() -> Void)?
        private var pressed = false

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard !pressed else { return }
            pressed = true
            onPress?()
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard pressed else { return }
            pressed = false
            onRelease?()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard pressed else { return }
            pressed = false
            onRelease?()
        }
    }
}
