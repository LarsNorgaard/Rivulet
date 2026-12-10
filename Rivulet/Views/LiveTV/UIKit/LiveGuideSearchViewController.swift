// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveGuideSearchViewController.swift
//  Rivulet
//
//  Live TV "Search": finds programmes in the loaded guide (not yet ended) and
//  opens the same programme menu as the guide (watch now, record). The system
//  search keyboard sits above a results list, one focus hierarchy as in the
//  Search tab. Matching runs off the main actor, debounced.
//

import UIKit
import Combine

final class LiveGuideSearchViewController: UIViewController {

    private let sourceIdFilter: String?
    private let onWatch: (UnifiedChannel) -> Void

    private let results = LiveGuideSearchResultsViewController()
    private let searchController: UISearchController
    private let searchContainer: UISearchContainerViewController
    private var searchTask: Task<Void, Never>?

    init(sourceIdFilter: String?, onWatch: @escaping (UnifiedChannel) -> Void) {
        self.sourceIdFilter = sourceIdFilter
        self.onWatch = onWatch
        // The results page is the search controller's results controller so the
        // keyboard collapses when focus moves into it (as in the Search tab).
        searchController = UISearchController(searchResultsController: results)
        searchContainer = UISearchContainerViewController(searchController: searchController)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.06, alpha: 1)

        searchController.searchResultsUpdater = self
        searchController.searchBar.placeholder = String(localized: "Search")
        // Otherwise a dimming view covers the results until the first query.
        searchController.obscuresBackgroundDuringPresentation = false

        results.onSelect = { [weak self] hit, frame in self?.openMenu(for: hit, sourceFrame: frame) }

        addChild(searchContainer)
        searchContainer.view.frame = view.bounds
        searchContainer.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(searchContainer.view)
        searchContainer.didMove(toParent: self)
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        // The bar alone never creates the keyboard on first mount; the container does.
        [searchController.searchBar, searchContainer]
    }

    private func openMenu(for hit: LiveGuideSearchHit, sourceFrame: CGRect?) {
        LiveProgramMenu.present(program: hit.program, channel: hit.channel, from: self,
                                sourceFrame: sourceFrame, onWatch: onWatch)
    }

    /// Debounced: each keystroke replaces the pending search.
    private func search(for query: String) {
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }

            let store = LiveTVDataStore.shared
            let lineup = LiveChannelLineup(
                channels: store.channels, sources: store.sources, sourceIdFilter: self.sourceIdFilter,
                favorites: { store.favorites(in: $0) })
            let channels = lineup.sourceChannels
            let epg = store.epg
            let now = Date()

            let hits = await Task.detached(priority: .userInitiated) {
                LiveGuideSearch.hits(for: query, channels: channels, epg: epg, now: now)
            }.value
            guard !Task.isCancelled else { return }
            self.results.show(hits: hits, query: query, now: now, loadedThrough: store.epgLoadedThrough)
        }
    }
}

extension LiveGuideSearchViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        search(for: searchController.searchBar.text ?? "")
    }
}

// MARK: - Results

private final class LiveGuideSearchResultsViewController: UIViewController {

    var onSelect: ((LiveGuideSearchHit, CGRect?) -> Void)?

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!
    private var hits: [String: LiveGuideSearchHit] = [:]
    private var now = Date()

    private let messageLabel = UILabel()
    private let noteLabel = UILabel()
    private var cancellables = Set<AnyCancellable>()

    private enum Metrics {
        static let side: CGFloat = MediaRowMetrics.rowLeading
        static let rowHeight: CGFloat = 112
        static let rowSpacing: CGFloat = 12
        static let noteHeight: CGFloat = 64
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let layout = UICollectionViewCompositionalLayout { _, _ in
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1),
                                                                heightDimension: .absolute(Metrics.rowHeight)))
            let group = NSCollectionLayoutGroup.vertical(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(Metrics.rowHeight)),
                subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.contentInsetsReference = .none
            section.interGroupSpacing = Metrics.rowSpacing
            section.contentInsets = .init(top: 24, leading: Metrics.side, bottom: 24, trailing: Metrics.side)
            return section
        }
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.delegate = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        messageLabel.font = .systemFont(ofSize: 30, weight: .medium)
        messageLabel.textColor = UIColor.white.withAlphaComponent(0.6)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.isHidden = true
        noteLabel.font = .systemFont(ofSize: 24, weight: .regular)
        noteLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        noteLabel.textAlignment = .center
        noteLabel.isHidden = true
        [messageLabel, noteLabel].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: noteLabel.topAnchor),

            noteLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Metrics.side),
            noteLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Metrics.side),
            noteLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            noteLabel.heightAnchor.constraint(equalToConstant: Metrics.noteHeight),

            messageLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            messageLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: Metrics.side),
            messageLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -Metrics.side),
        ])

        let registration = UICollectionView.CellRegistration<LiveGuideSearchCell, String> { [weak self] cell, _, id in
            guard let self, let hit = self.hits[id] else { return }
            cell.configure(with: hit, now: self.now)
        }
        dataSource = UICollectionViewDiffableDataSource<Int, String>(collectionView: collectionView) {
            collectionView, indexPath, id in
            collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: id)
        }

        // A recording set or cancelled elsewhere (the menu, the guide) marks
        // or unmarks the rows on screen, in place so focus stays.
        LiveTVDataStore.shared.$scheduledRecordings
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reconfigureVisibleRows() }
            .store(in: &cancellables)
    }

    private func reconfigureVisibleRows() {
        guard dataSource != nil else { return }
        let ids = collectionView.indexPathsForVisibleItems.compactMap { dataSource.itemIdentifier(for: $0) }
        guard !ids.isEmpty else { return }
        var snapshot = dataSource.snapshot()
        snapshot.reconfigureItems(ids)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    func show(hits found: [LiveGuideSearchHit], query: String, now: Date, loadedThrough: Date?) {
        loadViewIfNeeded()
        self.now = now
        var byId: [String: LiveGuideSearchHit] = [:]
        var ids: [String] = []
        for hit in found {
            let id = "\(hit.channel.id)|\(hit.program.id)"
            guard byId[id] == nil else { continue }
            byId[id] = hit
            ids.append(id)
        }
        hits = byId

        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        snapshot.appendItems(ids, toSection: 0)
        // Same ids, new content (the clock moved): reconfigure rather than reload.
        let existing = Set(dataSource.snapshot().itemIdentifiers)
        snapshot.reconfigureItems(ids.filter(existing.contains))
        dataSource.apply(snapshot, animatingDifferences: false)

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if ids.isEmpty && trimmed.count >= 2 {
            messageLabel.text = String(localized: "No results found for \"\(trimmed)\"")
            messageLabel.isHidden = false
        } else {
            messageLabel.isHidden = true
        }

        if let loadedThrough {
            let date = loadedThrough.formatted(date: .abbreviated, time: .omitted)
            noteLabel.text = String(localized: "Searching programmes through \(date)")
            noteLabel.isHidden = false
        } else {
            noteLabel.isHidden = true
        }
    }
}

extension LiveGuideSearchResultsViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let id = dataSource.itemIdentifier(for: indexPath), let hit = hits[id] else { return }
        let frame = collectionView.cellForItem(at: indexPath).map { $0.convert($0.bounds, to: nil) }
        onSelect?(hit, frame)
    }
}

// MARK: - Cell

/// One hit: the channel's logo, "<day> <time>" with a "Now" marker, the title,
/// and the episode number when there is one.
private final class LiveGuideSearchCell: UICollectionViewCell {

    private let backgroundPlate = UIView()
    private let logoView = UIImageView()
    private let nameInLogo = UILabel()
    private let timeLabel = UILabel()
    private let nowBadge = UILabel()
    private let recordIcon = UIImageView()
    private let recordLabel = UILabel()
    private let recordBadge = UIStackView()
    private let titleLabel = UILabel()
    private let episodeLabel = UILabel()

    private var logoTask: Task<Void, Never>?
    private var logoURL: URL?

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundPlate.backgroundColor = UIColor.white.withAlphaComponent(0.08)
        backgroundPlate.layer.cornerRadius = 16
        backgroundPlate.layer.cornerCurve = .continuous
        backgroundPlate.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(backgroundPlate)

        let logoPlate = UIView()
        logoPlate.backgroundColor = UIColor(white: 0.14, alpha: 1)
        logoPlate.layer.cornerRadius = 10
        logoPlate.layer.cornerCurve = .continuous
        logoPlate.clipsToBounds = true
        logoPlate.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(logoPlate)

        logoView.contentMode = .scaleAspectFit
        nameInLogo.font = .systemFont(ofSize: 20, weight: .bold)
        nameInLogo.textColor = .white
        nameInLogo.textAlignment = .center
        nameInLogo.numberOfLines = 1
        nameInLogo.adjustsFontSizeToFitWidth = true
        nameInLogo.minimumScaleFactor = 0.5
        nameInLogo.lineBreakMode = .byTruncatingTail
        nameInLogo.isHidden = true
        [logoView, nameInLogo].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            logoPlate.addSubview($0)
        }

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 24, weight: .medium)
        timeLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        nowBadge.text = String(localized: "Now")
        nowBadge.font = .systemFont(ofSize: 20, weight: .bold)
        nowBadge.textColor = .black
        nowBadge.backgroundColor = .systemGreen
        nowBadge.textAlignment = .center
        nowBadge.layer.cornerRadius = 6
        nowBadge.layer.cornerCurve = .continuous
        nowBadge.clipsToBounds = true
        nowBadge.setContentHuggingPriority(.required, for: .horizontal)
        nowBadge.setContentCompressionResistancePriority(.required, for: .horizontal)

        // A recording set for this airing: the guide's red.
        recordIcon.image = UIImage(systemName: "record.circle.fill")
        recordIcon.tintColor = .systemRed
        recordIcon.contentMode = .scaleAspectFit
        recordIcon.setContentHuggingPriority(.required, for: .horizontal)
        recordLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        recordLabel.textColor = .systemRed
        recordLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        recordBadge.axis = .horizontal
        recordBadge.alignment = .center
        recordBadge.spacing = 6
        recordBadge.addArrangedSubview(recordIcon)
        recordBadge.addArrangedSubview(recordLabel)
        recordBadge.isHidden = true

        let spacer = UIView()
        let timeRow = UIStackView(arrangedSubviews: [timeLabel, nowBadge, recordBadge, spacer])
        timeRow.axis = .horizontal
        timeRow.alignment = .center
        timeRow.spacing = 14

        titleLabel.font = .systemFont(ofSize: 30, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        let textStack = UIStackView(arrangedSubviews: [timeRow, titleLabel])
        textStack.axis = .vertical
        textStack.spacing = 6
        textStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(textStack)

        episodeLabel.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium)
        episodeLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        episodeLabel.textAlignment = .right
        episodeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        episodeLabel.setContentHuggingPriority(.required, for: .horizontal)
        episodeLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(episodeLabel)

        NSLayoutConstraint.activate([
            backgroundPlate.topAnchor.constraint(equalTo: contentView.topAnchor),
            backgroundPlate.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            backgroundPlate.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            backgroundPlate.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            logoPlate.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            logoPlate.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            logoPlate.widthAnchor.constraint(equalToConstant: 144),
            logoPlate.heightAnchor.constraint(equalToConstant: 81),

            logoView.centerXAnchor.constraint(equalTo: logoPlate.centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: logoPlate.centerYAnchor),
            logoView.widthAnchor.constraint(equalTo: logoPlate.widthAnchor, multiplier: 0.7),
            logoView.heightAnchor.constraint(equalTo: logoPlate.heightAnchor, multiplier: 0.7),

            nameInLogo.centerYAnchor.constraint(equalTo: logoPlate.centerYAnchor),
            nameInLogo.leadingAnchor.constraint(equalTo: logoPlate.leadingAnchor, constant: 8),
            nameInLogo.trailingAnchor.constraint(equalTo: logoPlate.trailingAnchor, constant: -8),

            textStack.leadingAnchor.constraint(equalTo: logoPlate.trailingAnchor, constant: 24),
            textStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: episodeLabel.leadingAnchor, constant: -24),

            episodeLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -28),
            episodeLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            recordIcon.widthAnchor.constraint(equalToConstant: 22),
            recordIcon.heightAnchor.constraint(equalToConstant: 22),

            nowBadge.widthAnchor.constraint(equalToConstant: 56),
            nowBadge.heightAnchor.constraint(equalToConstant: 30),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        logoTask?.cancel()
        logoTask = nil
        logoURL = nil
        logoView.image = nil
        nameInLogo.isHidden = true
        applyFocus(false)
    }

    func configure(with hit: LiveGuideSearchHit, now: Date) {
        let day = LiveGuideSearch.dayLabel(for: hit.program.startTime, now: now,
                                           calendar: .current, locale: .current)
        timeLabel.text = "\(day) \(Self.timeFormatter.string(from: hit.program.startTime))"
        nowBadge.isHidden = !hit.isOnNow
        let recording = LiveTVDataStore.shared.activeRecording(for: hit.program)
        recordBadge.isHidden = recording == nil
        recordLabel.text = recording?.status == .recording
            ? String(localized: "Recording Now") : String(localized: "Set to Record")
        titleLabel.text = hit.program.displayTitle
        if let episode = hit.program.episodeNumber, !episode.isEmpty {
            episodeLabel.text = episode
            episodeLabel.isHidden = false
        } else {
            episodeLabel.text = nil
            episodeLabel.isHidden = true
        }
        nameInLogo.text = hit.channel.name
        loadLogo(hit.channel.logoURL)

        isAccessibilityElement = true
        accessibilityLabel = [hit.channel.name, hit.program.displayTitle, timeLabel.text,
                              recording == nil ? nil : recordLabel.text]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private func loadLogo(_ url: URL?) {
        guard url != logoURL else { return }
        logoTask?.cancel()
        logoTask = nil
        logoURL = url
        logoView.image = nil
        guard let url else {
            nameInLogo.isHidden = false
            return
        }
        nameInLogo.isHidden = true
        logoTask = Task { [weak self] in
            let image = await ImageCacheManager.shared.image(for: url, quality: .thumb)?.legibleChannelLogo
            guard let self, !Task.isCancelled, self.logoURL == url else { return }
            self.logoTask = nil
            self.logoView.image = image
            self.nameInLogo.isHidden = image != nil
        }
    }

    // MARK: Focus

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView === self
        coordinator.addCoordinatedAnimations { self.applyFocus(focused) }
    }

    /// The system's own look: a light plate with dark text under focus.
    private func applyFocus(_ focused: Bool) {
        backgroundPlate.backgroundColor = focused ? UIColor.white.withAlphaComponent(0.92)
                                                  : UIColor.white.withAlphaComponent(0.08)
        titleLabel.textColor = focused ? .black : .white
        timeLabel.textColor = focused ? UIColor.black.withAlphaComponent(0.65) : UIColor.white.withAlphaComponent(0.7)
        episodeLabel.textColor = timeLabel.textColor
        transform = focused ? CGAffineTransform(scaleX: 1.02, y: 1.02) : .identity
    }
}
