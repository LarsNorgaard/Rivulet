// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowCell.swift
//  Rivulet
//
//  One channel in the Now grid: a 16:9 tile with the channel's logo (its name
//  when there is no logo), and under it what is on, how far through, and what
//  follows. No programme artwork. `configure(with:)` only changes content, so
//  the grid can refresh a visible cell every minute without moving focus.
//

import UIKit

final class LiveNowCell: UICollectionViewCell {
    static let reuseID = "LiveNowCell"
    /// Tile height over width.
    static let tileAspect: CGFloat = 9.0 / 16.0
    /// The text block under the tile: time, title, bar, next line.
    static let textHeight: CGFloat = 132

    private let tile = UIView()
    private let logoView = UIImageView()
    private let nameInTile = UILabel()

    private let timeLabel = UILabel()
    private let titleLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private let nextLabel = UILabel()
    private let textStack = UIStackView()

    private var logoTask: Task<Void, Never>?
    private var logoURL: URL?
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

        logoView.contentMode = .scaleAspectFit
        nameInTile.font = .systemFont(ofSize: 34, weight: .bold)
        nameInTile.textColor = .white
        nameInTile.textAlignment = .center
        nameInTile.numberOfLines = 2
        nameInTile.adjustsFontSizeToFitWidth = true
        nameInTile.minimumScaleFactor = 0.5
        nameInTile.lineBreakMode = .byTruncatingTail
        nameInTile.isHidden = true
        [logoView, nameInTile].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            tile.addSubview($0)
        }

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

            logoView.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            logoView.widthAnchor.constraint(equalTo: tile.widthAnchor, multiplier: 0.5),
            logoView.heightAnchor.constraint(equalTo: tile.heightAnchor, multiplier: 0.5),

            nameInTile.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            nameInTile.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 24),
            nameInTile.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -24),

            textStack.topAnchor.constraint(equalTo: tile.bottomAnchor, constant: 16),
            textStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            textStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),

            progressTrack.heightAnchor.constraint(equalToConstant: 4),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyProgress()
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
        tile.transform = .identity
        layer.zPosition = 0
        contentView.layer.shadowOpacity = 0
    }

    /// Content only: no subviews come or go, so a visible cell can be refreshed
    /// in place without the focus engine noticing.
    func configure(with entry: LiveNowEntry) {
        let channel = entry.channel
        nameInTile.text = channel.name
        loadLogo(channel.logoURL)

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
    /// loads, and for good if it never does.
    private func loadLogo(_ url: URL?) {
        guard url != logoURL else { return }
        logoTask?.cancel()
        logoTask = nil
        logoURL = url
        logoView.image = nil
        guard let url else {
            nameInTile.isHidden = false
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
        }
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
        }
    }
}
