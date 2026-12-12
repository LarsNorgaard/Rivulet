// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowCell.swift
//  Rivulet
//
//  One channel in the Now grid: a 16:9 tile and under it what is on, how far
//  through, and what follows. The tile shows the channel's logo (its name when
//  there is no logo) centred; when the current programme has landscape art, the
//  art fills the tile and the logo moves to the top-leading corner on a dark
//  gradient. `configure(with:)` only changes content, so the grid can refresh a
//  visible cell every minute without moving focus.
//

import UIKit

final class LiveNowCell: UICollectionViewCell {
    static let reuseID = "LiveNowCell"
    /// Tile height over width.
    static let tileAspect: CGFloat = 9.0 / 16.0
    /// The text block under the tile: time, title, bar, next line.
    static let textHeight: CGFloat = 132
    private static let cornerInset: CGFloat = 16
    private static let cornerLogoHeight: CGFloat = 44
    private static let cornerLogoMaxWidth: CGFloat = 120

    private let tile = UIView()
    private let artView = UIImageView()
    private let topShade = UIView()
    private let topShadeLayer = CAGradientLayer()
    private let logoView = UIImageView()
    private let nameInTile = UILabel()
    private let focusRing = UIView()

    private let timeLabel = UILabel()
    private let titleLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private let nextLabel = UILabel()
    private let textStack = UIStackView()

    private var logoTask: Task<Void, Never>?
    private var logoURL: URL?
    private var artTask: Task<Void, Never>?
    private var artURL: URL?
    /// True while the logo sits in the corner (the entry has a still URL).
    private var showsArt = false
    private var centeredConstraints: [NSLayoutConstraint] = []
    private var cornerConstraints: [NSLayoutConstraint] = []
    private var cornerLogoWidth: NSLayoutConstraint!
    /// How far through the programme, 0...1; applied against the track's real width on layout.
    private var progressFraction: CGFloat = 0

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)

        tile.backgroundColor = UIColor(white: 0.14, alpha: 1)
        tile.layer.cornerRadius = 16
        tile.layer.cornerCurve = .continuous
        tile.clipsToBounds = true
        tile.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(tile)

        // Shadow on the unclipped content view, so the lift reads on focus.
        contentView.layer.shadowColor = UIColor.black.cgColor
        contentView.layer.shadowOpacity = 0
        contentView.layer.shadowRadius = 24
        contentView.layer.shadowOffset = CGSize(width: 0, height: 16)

        artView.contentMode = .scaleAspectFill
        artView.clipsToBounds = true
        artView.alpha = 0
        topShade.isUserInteractionEnabled = false
        topShade.alpha = 0
        topShadeLayer.colors = [UIColor.black.withAlphaComponent(0.55).cgColor, UIColor.clear.cgColor]
        topShadeLayer.startPoint = CGPoint(x: 0.5, y: 0)
        topShadeLayer.endPoint = CGPoint(x: 0.5, y: 1)
        topShade.layer.addSublayer(topShadeLayer)

        logoView.contentMode = .scaleAspectFit
        nameInTile.font = .systemFont(ofSize: 34, weight: .bold)
        nameInTile.textColor = .white
        nameInTile.textAlignment = .center
        nameInTile.numberOfLines = 2
        nameInTile.adjustsFontSizeToFitWidth = true
        nameInTile.minimumScaleFactor = 0.5
        nameInTile.lineBreakMode = .byTruncatingTail
        nameInTile.isHidden = true
        [artView, topShade, logoView, nameInTile].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            tile.addSubview($0)
        }

        // Last subview of the tile, so it draws over art, shade, logo and text; the
        // ring makes the focused channel obvious from the sofa.
        focusRing.isUserInteractionEnabled = false
        focusRing.backgroundColor = .clear
        focusRing.layer.borderWidth = 5
        focusRing.layer.borderColor = UIColor.white.cgColor
        focusRing.layer.cornerRadius = 16
        focusRing.layer.cornerCurve = .continuous
        focusRing.alpha = 0
        focusRing.translatesAutoresizingMaskIntoConstraints = false
        tile.addSubview(focusRing)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 22, weight: .medium)
        timeLabel.textColor = UIColor.white.withAlphaComponent(0.72)
        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        nextLabel.font = .systemFont(ofSize: 22, weight: .regular)
        nextLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        nextLabel.lineBreakMode = .byTruncatingTail
        [timeLabel, titleLabel, nextLabel].forEach { $0.numberOfLines = 1 }

        progressTrack.backgroundColor = UIColor.white.withAlphaComponent(0.25)
        progressTrack.layer.cornerRadius = 2
        progressTrack.clipsToBounds = true
        progressFill.backgroundColor = .systemGreen
        progressTrack.addSubview(progressFill)
        progressTrack.translatesAutoresizingMaskIntoConstraints = false

        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 6
        textStack.translatesAutoresizingMaskIntoConstraints = false
        [timeLabel, titleLabel, progressTrack, nextLabel].forEach(textStack.addArrangedSubview)
        // Room around the bar, which is only 4 pt tall itself.
        textStack.setCustomSpacing(10, after: titleLabel)
        textStack.setCustomSpacing(10, after: progressTrack)
        contentView.addSubview(textStack)

        NSLayoutConstraint.activate([
            tile.topAnchor.constraint(equalTo: contentView.topAnchor),
            tile.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            tile.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            tile.heightAnchor.constraint(equalTo: tile.widthAnchor, multiplier: Self.tileAspect),

            artView.topAnchor.constraint(equalTo: tile.topAnchor),
            artView.bottomAnchor.constraint(equalTo: tile.bottomAnchor),
            artView.leadingAnchor.constraint(equalTo: tile.leadingAnchor),
            artView.trailingAnchor.constraint(equalTo: tile.trailingAnchor),

            topShade.topAnchor.constraint(equalTo: tile.topAnchor),
            topShade.leadingAnchor.constraint(equalTo: tile.leadingAnchor),
            topShade.trailingAnchor.constraint(equalTo: tile.trailingAnchor),
            topShade.heightAnchor.constraint(equalTo: tile.heightAnchor, multiplier: 0.4),

            focusRing.topAnchor.constraint(equalTo: tile.topAnchor),
            focusRing.bottomAnchor.constraint(equalTo: tile.bottomAnchor),
            focusRing.leadingAnchor.constraint(equalTo: tile.leadingAnchor),
            focusRing.trailingAnchor.constraint(equalTo: tile.trailingAnchor),

            textStack.topAnchor.constraint(equalTo: tile.bottomAnchor, constant: 16),
            textStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            textStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),

            progressTrack.heightAnchor.constraint(equalToConstant: 4),
        ])

        // Two placements for the logo / name: centred (no art) and top-leading (art).
        centeredConstraints = [
            logoView.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            logoView.widthAnchor.constraint(equalTo: tile.widthAnchor, multiplier: 0.5),
            logoView.heightAnchor.constraint(equalTo: tile.heightAnchor, multiplier: 0.5),

            nameInTile.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            nameInTile.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 24),
            nameInTile.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -24),
        ]
        cornerLogoWidth = logoView.widthAnchor.constraint(equalToConstant: Self.cornerLogoMaxWidth)
        cornerConstraints = [
            logoView.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: Self.cornerInset),
            logoView.topAnchor.constraint(equalTo: tile.topAnchor, constant: Self.cornerInset),
            logoView.heightAnchor.constraint(equalToConstant: Self.cornerLogoHeight),
            cornerLogoWidth,

            nameInTile.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: Self.cornerInset),
            nameInTile.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -Self.cornerInset),
            nameInTile.centerYAnchor.constraint(equalTo: logoView.centerYAnchor),
        ]
        NSLayoutConstraint.activate(centeredConstraints)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyProgress()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topShadeLayer.frame = topShade.bounds
        CATransaction.commit()
    }

    private func applyProgress() {
        progressFill.frame = CGRect(x: 0, y: 0, width: progressTrack.bounds.width * progressFraction,
                                    height: progressTrack.bounds.height)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        logoTask?.cancel()
        logoTask = nil
        logoURL = nil
        logoView.image = nil
        nameInTile.isHidden = true
        artTask?.cancel()
        artTask = nil
        artURL = nil
        artView.image = nil
        artView.alpha = 0
        topShade.alpha = 0
        setArtLayout(false)
        tile.transform = .identity
        focusRing.alpha = 0
        layer.zPosition = 0
        contentView.layer.shadowOpacity = 0
    }

    /// Content only: no subviews come or go, so a visible cell can be refreshed
    /// in place without the focus engine noticing.
    func configure(with entry: LiveNowEntry) {
        let channel = entry.channel
        nameInTile.text = channel.name
        loadLogo(channel.logoURL)
        loadArt(entry.current?.landscapeURL)

        if let current = entry.current {
            timeLabel.text = Self.timeRange(current)
            titleLabel.text = current.displayTitle
            timeLabel.isHidden = false
            titleLabel.isHidden = false
            progressFraction = CGFloat(min(max(entry.progress ?? 0, 0), 1))
            progressTrack.isHidden = entry.progress == nil
        } else {
            // Nothing on right now (a gap, or no guide at all): the channel's
            // own name stands where the title would.
            timeLabel.text = nil
            timeLabel.isHidden = true
            titleLabel.text = channel.name
            titleLabel.isHidden = false
            progressFraction = 0
            progressTrack.isHidden = true
        }
        if let next = entry.next {
            nextLabel.text = String(localized: "Next: \(next.displayTitle)")
            nextLabel.isHidden = false
        } else {
            nextLabel.text = nil
            nextLabel.isHidden = true
        }
        setNeedsLayout()

        isAccessibilityElement = true
        accessibilityLabel = [channel.name, entry.current?.displayTitle].compactMap { $0 }.joined(separator: ", ")
    }

    private static func timeRange(_ program: UnifiedProgram) -> String {
        "\(timeFormatter.string(from: program.startTime)) – \(timeFormatter.string(from: program.endTime))"
    }

    /// The logo when there is one; the channel's name in the tile until it
    /// loads, and for good if it never does. A logo already in memory is set
    /// on the spot, so a scrolled-in tile never shows it a runloop late.
    private func loadLogo(_ url: URL?) {
        guard url == nil || url != logoURL else { return }
        logoTask?.cancel()
        logoTask = nil
        logoURL = url
        logoView.image = nil
        guard let url else {
            nameInTile.isHidden = false
            updateCornerLogoWidth()
            return
        }
        if let cached = ImageCacheManager.shared.cachedImage(for: url, quality: .thumb) {
            logoView.image = cached.legibleChannelLogo
            nameInTile.isHidden = true
            updateCornerLogoWidth()
            return
        }
        // Hidden while it loads, shown if the load comes back empty.
        nameInTile.isHidden = true
        logoTask = Task { [weak self] in
            let image = await ImageCacheManager.shared.image(for: url, quality: .thumb)?.legibleChannelLogo
            guard let self, !Task.isCancelled, self.logoURL == url else { return }
            self.logoTask = nil
            self.logoView.image = image
            self.nameInTile.isHidden = image != nil
            self.updateCornerLogoWidth()
        }
    }

    /// The programme's still, when it has one. The layout follows whether
    /// there IS a still URL, decided here and now, never by when the image
    /// arrives: the logo sits in its final place from the first frame and only
    /// the still fades in. Same URL again does nothing.
    private func loadArt(_ url: URL?) {
        guard url != artURL else { return }
        artTask?.cancel()
        artTask = nil
        artURL = url
        guard let url else {
            setArtLayout(false)
            guard artView.image != nil else {
                artView.alpha = 0
                topShade.alpha = 0
                return
            }
            UIView.animate(withDuration: 0.2) {
                self.artView.alpha = 0
                self.topShade.alpha = 0
            } completion: { _ in
                // A new still may have arrived meanwhile; only clear when still none.
                if self.artURL == nil { self.artView.image = nil }
            }
            return
        }
        setArtLayout(true)
        if let cached = ImageCacheManager.shared.cachedImage(for: url, quality: .thumb) {
            artView.image = cached
            artView.alpha = 1
            topShade.alpha = 1
            return
        }
        artView.image = nil
        artView.alpha = 0
        topShade.alpha = 0
        artTask = Task { [weak self] in
            let image = await ImageCacheManager.shared.image(for: url, quality: .thumb)
            guard let self, !Task.isCancelled, self.artURL == url else { return }
            self.artTask = nil
            guard let image else {
                // The still never came: the logo goes back to the middle (rare).
                self.setArtLayout(false)
                return
            }
            self.artView.image = image
            UIView.animate(withDuration: 0.2) {
                self.artView.alpha = 1
                self.topShade.alpha = 1
            }
        }
    }

    /// Swaps the logo / name between the centre (no art) and the top-leading corner (art).
    private func setArtLayout(_ art: Bool) {
        guard art != showsArt else { return }
        showsArt = art
        if art {
            NSLayoutConstraint.deactivate(centeredConstraints)
            NSLayoutConstraint.activate(cornerConstraints)
        } else {
            NSLayoutConstraint.deactivate(cornerConstraints)
            NSLayoutConstraint.activate(centeredConstraints)
        }
        nameInTile.textAlignment = art ? .left : .center
        nameInTile.numberOfLines = art ? 1 : 2
        nameInTile.font = .systemFont(ofSize: art ? 26 : 34, weight: .bold)
        updateCornerLogoWidth()
    }

    /// In the corner the logo box hugs the logo's own shape (up to the max
    /// width), so a narrow logo sits flush with the inset instead of centred in a wide box.
    private func updateCornerLogoWidth() {
        var width = Self.cornerLogoMaxWidth
        if let size = logoView.image?.size, size.height > 0 {
            width = min(Self.cornerLogoMaxWidth, Self.cornerLogoHeight * size.width / size.height)
        }
        cornerLogoWidth.constant = max(width, 1)
    }

    // MARK: Focus

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView === self
        // The grown tile draws over its neighbours' gap.
        layer.zPosition = focused ? 1 : 0
        coordinator.addCoordinatedAnimations {
            self.tile.transform = focused ? CGAffineTransform(scaleX: 1.08, y: 1.08) : .identity
            self.contentView.layer.shadowOpacity = focused ? 0.55 : 0
            self.focusRing.alpha = focused ? 1 : 0
        }
    }
}
