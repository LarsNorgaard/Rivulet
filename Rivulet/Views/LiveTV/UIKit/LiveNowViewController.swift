// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowViewController.swift
//  Rivulet
//
//  The Live TV "Now" page: every channel as a logo tile, three across, with
//  what is on, how far through and what follows. Select plays the channel the
//  way What's On does (full screen, corner player, multiview); hold opens the
//  programme menu. A category button filters by the guide's own groups.
//

import UIKit
import Combine

final class LiveNowViewController: UIViewController {

    private let sourceIdFilter: String?

    /// Asks the host to put focus on its tab track.
    var onRequestTabs: (() -> Void)?
    /// The corner player appeared or went away: the host re-aims Down from its tabs.
    var onCornerPlayerChange: (() -> Void)?

    /// The corner player as a focus target, only while it is showing and focusable.
    var cornerPlayerFocusTarget: UIView? {
        (!miniPlayer.isHidden && miniPlayer.isFocusable) ? miniPlayer : nil
    }

    // Header strip: the category button, and the corner player when there is one.
    private let categoryButton = UIButton(type: .system)
    private let miniPlayer = LiveMiniPlayerView()
    private var miniSession: LiveTVSessionHandoff?
    private let headerGuide = UILayoutGuide()
    private var headerHeight: NSLayoutConstraint!
    /// Menu's focus targets, read once by `preferredFocusEnvironments`.
    private var pendingMiniPlayerFocus = false
    private var pendingTopRowFocus = false
    /// The channel the player was on when it closed: focus goes back to its tile.
    private var pendingFocusChannelId: String?

    // Grid
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!
    /// Channels on screen, in grid order, each id once.
    private var channels: [UnifiedChannel] = []
    private var entries: [String: LiveNowEntry] = [:]
    private var selectedGroup: String?
    /// What the category menu was last built from.
    private var menuGroups: [String]?
    private var menuSelection: String?

    private let emptyLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .large)

    private var cancellables = Set<AnyCancellable>()
    private var minuteTimer: Timer?
    private var refreshTask: Task<Void, Never>?
    /// Something full screen is over the page (the player, multiview). Leaving
    /// for one of those is not leaving Live TV, so the corner player is not
    /// stopped for it.
    private var isCoveredByModal = false
    /// The corner channel the page was showing when it left the screen for
    /// another tab: it comes back on return (see `restoreMini`).
    private var resumeChannel: UnifiedChannel?
    /// The unseen player rejoining that channel for the corner, while it joins.
    private weak var restoringPlayer: LiveTVAetherPlayerViewController?

    private static let columns = 3

    private enum Metrics {
        static let side: CGFloat = MediaRowMetrics.rowLeading
        static let headerTop: CGFloat = 20
        static let buttonHeight: CGFloat = 66
        /// The corner player: 16:9 and the same size as What's On's.
        static let miniSize = CGSize(width: 400, height: 225)
        static let rowSpacing: CGFloat = 56
        /// Clear room above the first row for a focused tile's growth.
        static let gridTop: CGFloat = 24
        static let gridBottom: CGFloat = 80
        static var plainHeader: CGFloat { headerTop + buttonHeight + 12 }
        static var miniHeader: CGFloat { headerTop + miniSize.height + 12 }
    }

    init(sourceIdFilter: String?) {
        self.sourceIdFilter = sourceIdFilter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.06, alpha: 1)
        setUpGrid()
        setUpHeader()

        emptyLabel.text = String(localized: "No channels yet. Add a Live TV source in Settings.")
        emptyLabel.font = .systemFont(ofSize: 30, weight: .medium)
        emptyLabel.textColor = UIColor.white.withAlphaComponent(0.6)
        emptyLabel.isHidden = true
        spinner.color = .white
        spinner.hidesWhenStopped = true
        [emptyLabel, spinner].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        NSLayoutConstraint.activate([
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        let store = LiveTVDataStore.shared
        Publishers.CombineLatest4(store.$channels, store.$epg, store.$sources,
                                 store.$favoriteIds.combineLatest(store.$unfavoritedIds))
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _, _, _, _ in self?.refresh() }
            .store(in: &cancellables)
        store.$isLoadingChannels
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateEmptyState() }
            .store(in: &cancellables)
        // Backgrounding ends the corner channel too: its tune expires (#390).
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in self?.stopMini() }
            .store(in: &cancellables)

        Task { @MainActor in
            if store.channels.isEmpty { await store.loadChannels() }
            if store.epg.isEmpty { await store.loadEPG(startDate: Date(), hours: 12) }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isCoveredByModal = false
        refresh()
        startMinuteTimer()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Again on each appear: handlers are asked newest first.
        MenuPressInterceptor.register(self)
        // Back from another tab: the corner channel that stopped there starts again.
        if let channel = resumeChannel {
            resumeChannel = nil
            if miniSession == nil, presentedViewController == nil { restoreMini(channel) }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        MenuPressInterceptor.resign(self)
        minuteTimer?.invalidate()
        minuteTimer = nil
        // Another tab or page: the corner channel ends here, as in What's On.
        if !isCoveredByModal {
            // Remember the channel, so coming back to this tab restarts it.
            resumeChannel = miniSession?.channel
            abortRestore()
            stopMini()
        }
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if pendingMiniPlayerFocus { return [miniPlayer] }
        if let id = pendingFocusChannelId, let path = dataSource?.indexPath(for: id),
           let cell = collectionView?.cellForItem(at: path) {
            return [cell]
        }
        if pendingTopRowFocus, let top = collectionView?.cellForItem(at: IndexPath(item: 0, section: 0)) {
            return [top]
        }
        return [collectionView].compactMap { $0 }
    }

    /// The corner player is a focus stop sitting right above the right column,
    /// so Up from a first-row tile there lands on it, and the tab track above
    /// it (a guide across the page, behind the player's frame) is never asked.
    /// Up from the top row means the tabs: refuse the corner player and send
    /// focus there. The corner player stays reachable from the tabs and by Menu.
    override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool {
        if context.focusHeading == .up, context.nextFocusedView === miniPlayer,
           let previous = context.previouslyFocusedView, previous.isDescendant(of: collectionView) {
            DispatchQueue.main.async { [weak self] in self?.onRequestTabs?() }
            return false
        }
        return super.shouldUpdateFocus(in: context)
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        // The wanted tile has focus (or something else took it): stop asking.
        if pendingFocusChannelId != nil, context.nextFocusedView?.isDescendant(of: collectionView) == true {
            pendingFocusChannelId = nil
        }
    }

    // MARK: - Header

    private func setUpHeader() {
        var configuration = UIButton.Configuration.gray()
        configuration.title = String(localized: "All Channels")
        configuration.image = UIImage(systemName: "chevron.up.chevron.down")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 12
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 28, bottom: 12, trailing: 28)
        categoryButton.configuration = configuration
        categoryButton.showsMenuAsPrimaryAction = true
        categoryButton.isHidden = true
        categoryButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(categoryButton)

        miniPlayer.isHidden = true
        // A focus stop, so Menu has somewhere to come back to, as in What's On.
        miniPlayer.isFocusable = true
        let select = UITapGestureRecognizer(target: self, action: #selector(selectMiniPlayer))
        select.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
        miniPlayer.addGestureRecognizer(select)
        miniPlayer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(miniPlayer)

        NSLayoutConstraint.activate([
            categoryButton.topAnchor.constraint(equalTo: view.topAnchor, constant: Metrics.headerTop),
            categoryButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Metrics.side),
            categoryButton.heightAnchor.constraint(equalToConstant: Metrics.buttonHeight),

            miniPlayer.topAnchor.constraint(equalTo: view.topAnchor, constant: Metrics.headerTop),
            miniPlayer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Metrics.side),
            miniPlayer.widthAnchor.constraint(equalToConstant: Metrics.miniSize.width),
            miniPlayer.heightAnchor.constraint(equalToConstant: Metrics.miniSize.height),
        ])
    }

    /// Rebuilt only when the groups or the pick change, so the open menu is not
    /// replaced under the viewer's finger on every refresh.
    private func updateMenu(groups: [String]) {
        guard groups != menuGroups || selectedGroup != menuSelection else { return }
        menuGroups = groups
        menuSelection = selectedGroup
        categoryButton.isHidden = groups.isEmpty
        guard !groups.isEmpty else { return }

        var actions = [UIAction(title: String(localized: "All Channels"),
                                state: selectedGroup == nil ? .on : .off) { [weak self] _ in
            self?.select(group: nil)
        }]
        for group in groups {
            actions.append(UIAction(title: group, state: selectedGroup == group ? .on : .off) { [weak self] _ in
                self?.select(group: group)
            })
        }
        categoryButton.menu = UIMenu(children: actions)
        categoryButton.configuration?.title = selectedGroup ?? String(localized: "All Channels")
    }

    private func select(group: String?) {
        guard group != selectedGroup else { return }
        selectedGroup = group
        scrollToTop()
        refresh()
    }

    private func setHeaderHeight(mini: Bool) {
        // Always room for the corner player, so the grid never moves when it comes or goes.
        headerHeight.constant = Metrics.miniHeader
        view.layoutIfNeeded()
    }

    // MARK: - Grid

    private func setUpGrid() {
        let width = MediaRowMetrics.gridWidth(columns: Self.columns)
        let height = (width * LiveNowCell.tileAspect).rounded(.down) + 16 + LiveNowCell.textHeight
        let layout = UICollectionViewCompositionalLayout { _, _ in
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .absolute(width),
                                                                heightDimension: .absolute(height)))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(height)),
                subitems: [item])
            group.interItemSpacing = .fixed(MediaRowMetrics.tileGap)
            let section = NSCollectionLayoutSection(group: group)
            section.contentInsetsReference = .none
            section.interGroupSpacing = Metrics.rowSpacing
            section.contentInsets = .init(top: Metrics.gridTop, leading: MediaRowMetrics.rowLeading,
                                          bottom: Metrics.gridBottom, trailing: MediaRowMetrics.rowTrailing)
            return section
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.clipsToBounds = true
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.delegate = self
        collectionView.addGestureRecognizer(
            TileLongPress.makeRecognizer(target: self, action: #selector(handleLongPress(_:))))
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        view.addLayoutGuide(headerGuide)
        headerHeight = headerGuide.heightAnchor.constraint(equalToConstant: Metrics.miniHeader)
        NSLayoutConstraint.activate([
            headerGuide.topAnchor.constraint(equalTo: view.topAnchor),
            headerHeight,
            collectionView.topAnchor.constraint(equalTo: headerGuide.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let registration = UICollectionView.CellRegistration<LiveNowCell, String> { [weak self] cell, _, id in
            guard let entry = self?.entries[id] else { return }
            cell.configure(with: entry)
        }
        dataSource = UICollectionViewDiffableDataSource<Int, String>(collectionView: collectionView) {
            collectionView, indexPath, id in
            collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: id)
        }
    }

    private func scrollToTop() {
        collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: false)
        collectionView.layoutIfNeeded()
    }

    // MARK: - Refresh

    /// Aligned to the minute: what is on, and how far through, moves then.
    private func startMinuteTimer() {
        minuteTimer?.invalidate()
        let calendar = Calendar.current
        let nextMinute = calendar.nextDate(after: Date(), matching: DateComponents(second: 0),
                                           matchingPolicy: .nextTime) ?? Date().addingTimeInterval(60)
        let timer = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
    }

    /// Rebuild the lineup and the entries behind it, off the main actor, then
    /// hand them to the visible cells in place.
    private func refresh() {
        guard dataSource != nil else { return }
        let store = LiveTVDataStore.shared
        let epg = store.epg
        let now = Date()
        let lineup = LiveChannelLineup(
            channels: store.channels, sources: store.sources, sourceIdFilter: sourceIdFilter,
            favorites: { store.favorites(in: $0) },
            moviesNow: LiveChannelLineup.channelsAiringMovies(epg, at: now))
        // A category that vanished on a refresh falls back to everything.
        if let group = selectedGroup, !lineup.groupTitles.contains(group) { selectedGroup = nil }
        updateMenu(groups: lineup.groupTitles)

        var seen = Set<String>()
        let shown = lineup.channels(in: selectedGroup).filter { seen.insert($0.id).inserted }

        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            let built = await Task.detached(priority: .userInitiated) { () -> [String: LiveNowEntry] in
                var map: [String: LiveNowEntry] = [:]
                map.reserveCapacity(shown.count)
                for channel in shown {
                    map[channel.id] = LiveNowGuide.entry(for: channel, programs: epg[channel.id] ?? [], now: now)
                }
                return map
            }.value
            guard let self, !Task.isCancelled else { return }
            self.apply(channels: shown, entries: built)
        }
    }

    private func apply(channels shown: [UnifiedChannel], entries built: [String: LiveNowEntry]) {
        channels = shown
        entries = built
        let ids = shown.map(\.id)
        var snapshot = dataSource.snapshot()
        if snapshot.itemIdentifiers == ids {
            // Same tiles: new content only. Reconfigure keeps the cells, so
            // focus stays where it is.
            snapshot.reconfigureItems(ids)
        } else {
            let existing = Set(snapshot.itemIdentifiers)
            snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(ids, toSection: 0)
            snapshot.reconfigureItems(ids.filter(existing.contains))
        }
        dataSource.apply(snapshot, animatingDifferences: false)
        updateEmptyState()
    }

    private func updateEmptyState() {
        let empty = channels.isEmpty
        let loading = LiveTVDataStore.shared.isLoadingChannels
        if empty && loading {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
        emptyLabel.isHidden = !(empty && !loading)
    }

    // MARK: - Actions

    @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, presentedViewController == nil,
              let path = TileLongPress.focusedCell(in: collectionView),
              let id = dataSource.itemIdentifier(for: path), let entry = entries[id],
              let cell = collectionView.cellForItem(at: path) else { return }
        LiveProgramMenu.present(
            program: entry.current,
            channel: entry.channel,
            from: self,
            sourceFrame: cell.convert(cell.bounds, to: nil),
            onWatch: { [weak self] channel in self?.play(channel) },
            onMultiview: { [weak self] channel in self?.openMultiview(adding: channel) }
        )
    }

    /// Full screen on the glass rail. The corner channel comes back
    /// as it is; any other channel replaces it.
    func play(_ channel: UnifiedChannel) {
        resumeChannel = nil
        // A corner rejoin still in flight gives way first: it holds the presentation.
        if let hidden = restoringPlayer {
            restoringPlayer = nil
            hidden.dismiss(animated: false) { [weak self] in self?.play(channel) }
            return
        }
        var adopting: LiveTVSessionHandoff?
        if let mini = takeMini() {
            if mini.channel.id == channel.id {
                adopting = mini
            } else {
                mini.stop()
            }
        }
        presentPlayer(LiveTVAetherPlayerViewController(channel: channel, adopting: adopting))
    }

    /// `animated: false` when multiview has just grown the tile full screen.
    private func play(adopting session: LiveTVSessionHandoff, animated: Bool = true) {
        stopMini()
        presentPlayer(LiveTVAetherPlayerViewController(channel: session.channel,
                                                       adopting: session), animated: animated)
    }

    private func presentPlayer(_ player: LiveTVAetherPlayerViewController, animated: Bool = true) {
        player.modalPresentationStyle = .fullScreen
        player.onMinimize = { [weak self] session in self?.showMini(session) }
        player.onOpenMultiview = { [weak self] session in
            self?.presentMultiview(adopting: session, adding: nil, fromPlayer: true)
        }
        player.onWatchWithScores = { [weak self, weak player] in
            player?.openMultiview { self?.presentMultiview(adopting: $0, adding: nil, fromPlayer: true, scores: true) }
        }
        // The viewer may have changed channel in the player: land on the one
        // that was on screen last.
        player.onDismiss = { [weak self] channel in self?.focusTile(for: channel.id) }
        isCoveredByModal = true
        present(player, animated: animated)
    }

    /// Multiview with the corner channel (when there is one) and `channel`.
    private func openMultiview(adding channel: UnifiedChannel) {
        presentMultiview(adopting: takeMini(), adding: channel)
    }

    /// `fromPlayer`: the full-screen player just closed without animation, and
    /// multiview takes over its picture (see `entersFromFullScreen`).
    private func presentMultiview(adopting session: LiveTVSessionHandoff?, adding channel: UnifiedChannel?,
                                  fromPlayer: Bool = false, scores: Bool = false) {
        let multiview = LiveMultiviewViewController(adopting: session, adding: channel,
                                                    sourceIdFilter: sourceIdFilter)
        multiview.entersFromFullScreen = fromPlayer
        multiview.startsWithScores = scores
        multiview.onWatchFullScreen = { [weak self] session in
            self?.play(adopting: session, animated: false)
        }
        isCoveredByModal = true
        present(multiview, animated: !fromPlayer)
    }

    /// Put focus on a channel's tile, scrolling it in first when it is off screen.
    private func focusTile(for channelId: String) {
        guard let path = dataSource.indexPath(for: channelId) else { return }
        pendingFocusChannelId = channelId
        collectionView.scrollToItem(at: path, at: .centeredVertically, animated: false)
        collectionView.layoutIfNeeded()
        if let cell = collectionView.cellForItem(at: path),
           let system = UIFocusSystem.focusSystem(for: view) {
            system.requestFocusUpdate(to: cell)
            system.updateFocusIfNeeded()
        }
    }

    // MARK: - Corner player

    private func showMini(_ session: LiveTVSessionHandoff) {
        if let old = miniSession, old !== session { old.stop() }
        miniSession = session
        miniPlayer.show(session)
        miniPlayer.isHidden = false
        setHeaderHeight(mini: true)
        // Still watching, only smaller: no screensaver over it.
        UIApplication.shared.isIdleTimerDisabled = true
        onCornerPlayerChange?()
    }

    /// Rejoin `channel` for the corner player after another tab stopped it.
    /// The full-screen player does the join, unseen (`startsMinimized`), and
    /// hands the session back through `onMinimize`, as it does for a viewer
    /// leaving it: one path into the corner, no second player setup.
    private func restoreMini(_ channel: UnifiedChannel) {
        let player = LiveTVAetherPlayerViewController(channel: channel)
        player.startsMinimized = true
        player.modalPresentationStyle = .overFullScreen
        player.onMinimize = { [weak self, weak player] session in
            // Only the rejoin this page is still waiting for may take the corner.
            guard let self, player != nil, self.restoringPlayer === player,
                  self.isViewLoaded, self.view.window != nil, self.miniSession == nil else {
                session.stop()
                return
            }
            self.restoringPlayer = nil
            self.showMini(session)
        }
        restoringPlayer = player
        present(player, animated: false)
        // A join that never finishes must not hold the page: give up quietly.
        Task { @MainActor [weak self, weak player] in
            try? await Task.sleep(for: .seconds(20))
            guard let self, let player, self.restoringPlayer === player else { return }
            self.restoringPlayer = nil
            player.dismiss(animated: false)
        }
    }

    /// Drop a corner rejoin that has not finished: its session is stopped.
    private func abortRestore() {
        guard let hidden = restoringPlayer else { return }
        restoringPlayer = nil
        hidden.dismiss(animated: false)
    }

    /// Hand the corner session to someone else, leaving the corner empty.
    private func takeMini() -> LiveTVSessionHandoff? {
        guard let session = miniSession else { return nil }
        miniSession = nil
        miniPlayer.release()
        miniPlayer.isHidden = true
        setHeaderHeight(mini: false)
        // Whoever takes the session over (player, multiview) holds the
        // screensaver off itself.
        UIApplication.shared.isIdleTimerDisabled = false
        onCornerPlayerChange?()
        return session
    }

    private func stopMini() {
        takeMini()?.stop()
    }

    /// Back full screen: `play` adopts the corner session for its channel.
    @objc private func selectMiniPlayer() {
        if let channel = miniSession?.channel { play(channel) }
    }
}

// MARK: - Selection

extension LiveNowViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let id = dataSource.itemIdentifier(for: indexPath), let channel = entries[id]?.channel else { return }
        play(channel)
    }
}

// MARK: - Menu and sidebar

extension LiveNowViewController: MenuBackHandling, SidebarTabReselecting {
    func reselectSidebarTab() {
        ScrollToTopTransition.perform(in: collectionView) {
            scrollToTop()
            pendingMiniPlayerFocus = !miniPlayer.isHidden
            pendingTopRowFocus = !pendingMiniPlayerFocus
            setNeedsFocusUpdate()
            updateFocusIfNeeded()
            pendingMiniPlayerFocus = false
            pendingTopRowFocus = false
        }
    }

    /// As in What's On: Menu focuses the corner player, or the top row when
    /// there is none, and returns the page to its top. From the corner player,
    /// the top row or the category button it declines, so the sidebar opens.
    func handleMenuBack() -> Bool {
        // Focus must be in this page: a player or menu presented over it holds
        // focus in its own views, and Menu keeps its meaning there.
        guard isViewLoaded, let system = UIFocusSystem.focusSystem(for: view),
              let focused = system.focusedItem as? UIView,
              focused.isDescendant(of: view), !focused.isDescendant(of: miniPlayer)
        else { return false }
        // Requested from this controller, which holds focus (one aimed at the
        // corner player is ignored), and before the scroll, which can take the
        // focused cell away.
        if !miniPlayer.isHidden {
            pendingMiniPlayerFocus = true
            setNeedsFocusUpdate()
            updateFocusIfNeeded()
            pendingMiniPlayerFocus = false
            if system.focusedItem === miniPlayer {
                scrollToTop()
                return true
            }
        }
        guard let path = TileLongPress.focusedCell(in: collectionView),
              path.item >= Self.columns else { return false }
        // Scroll first here: the top row's cell must exist to be preferred.
        scrollToTop()
        pendingTopRowFocus = true
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
        pendingTopRowFocus = false
        return true
    }
}
