import UIKit

extension UIPress {
    /// Whether this press is Space or Return, the two keys a focused control answers as a tap.
    var activatesControl: Bool {
        switch key?.keyCode {
        case .keyboardSpacebar, .keyboardReturnOrEnter, .keypadEnter: true
        default: false
        }
    }
}
