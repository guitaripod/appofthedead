import UIKit

/// Pays for a kind of cell before a list is scrolled to it: the first of each kind loads its faces, symbols and controls,
/// which is a dropped frame when it happens under a moving thumb and nothing at all while a screen opens.
enum FirstUse {
    static func build(_ kinds: [UICollectionViewCell.Type], width: CGFloat = 320, height: CGFloat = 80) {
        for kind in kinds {
            let cell = kind.init(frame: CGRect(x: 0, y: 0, width: width, height: height))
            cell.layoutIfNeeded()
        }
    }
}
