// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import UIKit

/// The short glass pill shown when a film starts, saying how the picture is shown
/// (see `VideoFormatLabel`). Non-interactive and exactly its own footprint, so it
/// never touches the focus engine; hidden whenever it is not on screen.
final class VideoFormatBadgeView: UIView {

    private enum Metrics {
        static let cornerRadius: CGFloat = 26
        static let horizontalPadding: CGFloat = 28
        static let verticalPadding: CGFloat = 14
        static let maxWidth: CGFloat = 1100
        static let fade: TimeInterval = 0.25
    }

    private let glass = makePaneGlass(cornerRadius: Metrics.cornerRadius)
    private let label = UILabel()
    private var isShown = false

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isHidden = true
        alpha = 0

        label.font = .systemFont(ofSize: 26, weight: .medium)
        label.textColor = .white
        label.numberOfLines = 2
        applyChromeTextShadow([label])

        [glass, label].forEach {
            addSubview($0)
            $0.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(lessThanOrEqualToConstant: Metrics.maxWidth),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.verticalPadding),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Metrics.verticalPadding),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.horizontalPadding),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.horizontalPadding),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Fades in with `text`, or fades out on nil.
    func show(_ text: String?) {
        guard let text else { return hide() }
        label.text = text
        isShown = true
        isHidden = false
        UIView.animate(withDuration: Metrics.fade, delay: 0, options: .beginFromCurrentState) {
            self.alpha = 1
        }
    }

    private func hide() {
        guard isShown else { return }
        isShown = false
        UIView.animate(withDuration: Metrics.fade, delay: 0, options: .beginFromCurrentState, animations: {
            self.alpha = 0
        }, completion: { _ in
            if !self.isShown { self.isHidden = true }
        })
    }
}
