// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowContainerViewController.swift
//  Rivulet
//
//  The Live TV "Now" layout: a top bar (title and clock on the left, one
//  segmented track of three tabs, Now, TV Guide and Search, on the right) over
//  the page each one shows. Always opens on Now. The guide is the existing
//  SwiftUI page, handed in as a whole-page child so this file stays UIKit.
//

import UIKit

/// One segment of the tab track. Drawn by hand so the system focus platter
/// does not sit on top of it: selected is a white capsule, focus lifts.
private final class TabSegmentView: UIControl {
    private let label = UILabel()

    /// The tab whose page is showing.
    var isChosen = false {
        didSet { refresh() }
    }

    init(title: String) {
        super.init(frame: .zero)
        label.text = title
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 30),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -30),
        ])
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 10)
        layer.shadowRadius = 16
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var canBecomeFocused: Bool { true }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        coordinator.addCoordinatedAnimations({ [weak self] in
            self?.refresh()
        }, completion: nil)
    }

    // A select press is this control's own action; the others go on up.
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) { return }
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) {
            sendActions(for: .primaryActionTriggered)
            return
        }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) { return }
        super.pressesCancelled(presses, with: event)
    }

    private func refresh() {
        let focused = isFocused
        if isChosen {
            backgroundColor = .white
            label.textColor = .black
            label.font = .systemFont(ofSize: 29, weight: .medium)
        } else {
            backgroundColor = focused ? UIColor.white.withAlphaComponent(0.25) : .clear
            label.textColor = UIColor.white.withAlphaComponent(0.8)
            label.font = .systemFont(ofSize: 29, weight: .regular)
        }
        transform = focused ? CGAffineTransform(scaleX: 1.06, y: 1.06) : .identity
        layer.shadowOpacity = focused ? 0.35 : 0
    }
}

/// The capsule that holds the segments. Focus entering it lands on the chosen one.
private final class TabTrackView: UIView {
    weak var preferredSegment: UIView?

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [preferredSegment].compactMap { $0 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}

final class LiveNowContainerViewController: UIViewController {

    private enum Tab: Int, CaseIterable {
        case now, guide, search

        var title: String {
            switch self {
            case .now: return String(localized: "Now")
            case .guide: return String(localized: "TV Guide")
            case .search: return String(localized: "Search")
            }
        }
    }

    private let sourceIdFilter: String?
    private let makeGuide: () -> UIViewController

    private let titleLabel = UILabel()
    private let tabTrack = TabTrackView()
    private let tabRow = UIStackView()
    private var tabButtons: [Tab: TabSegmentView] = [:]
    private var clockTimer: Timer?
    /// Set while the focus is being sent to the tab track from the page.
    private var pendingTabFocus = false
    private let childContainer = UIView()
    /// Sits across the page under the tab track. From the page it sends Up to
    /// the chosen tab, so a tile far to the left still reaches the track (which
    /// sits at the right). While a tab has focus it sends Down into the page
    /// (see `updateTabGuide`), so Down works from any segment, whatever sits
    /// right below it.
    private let tabGuide = UIFocusGuide()
    /// A tab segment has focus (kept by `didUpdateFocus`).
    private var focusIsOnTab = false

    private lazy var nowViewController: LiveNowViewController = {
        let controller = LiveNowViewController(sourceIdFilter: sourceIdFilter)
        controller.onRequestTabs = { [weak self] in self?.focusTabs() }
        controller.onCornerPlayerChange = { [weak self] in self?.updateTabGuide() }
        return controller
    }()
    private var guideViewController: UIViewController?
    private var searchViewController: LiveGuideSearchViewController?

    private var selectedTab: Tab = .now
    private var activeChild: UIViewController?
    /// A tab was just chosen: focus goes into its page, once.
    private var pendingChildFocus = false

    private enum Metrics {
        static let side: CGFloat = MediaRowMetrics.rowLeading
        static let top: CGFloat = 20
        /// The track: 54 pt segments with 6 pt around them.
        static let buttonHeight: CGFloat = 66
        static let trackPadding: CGFloat = 6
        static let bottom: CGFloat = 12
    }

    init(sourceIdFilter: String?, makeGuide: @escaping () -> UIViewController) {
        self.sourceIdFilter = sourceIdFilter
        self.makeGuide = makeGuide
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.06, alpha: 1)

        titleLabel.font = .systemFont(ofSize: 29, weight: .regular)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.6)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        updateClock()

        tabTrack.backgroundColor = UIColor.white.withAlphaComponent(0.10)
        tabTrack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabTrack)

        tabRow.axis = .horizontal
        tabRow.spacing = 0
        tabRow.alignment = .fill
        tabRow.translatesAutoresizingMaskIntoConstraints = false
        tabTrack.addSubview(tabRow)
        for tab in Tab.allCases {
            let button = makeTabButton(tab)
            tabButtons[tab] = button
            tabRow.addArrangedSubview(button)
        }

        childContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(childContainer)

        view.addLayoutGuide(tabGuide)

        NSLayoutConstraint.activate([
            tabTrack.topAnchor.constraint(equalTo: view.topAnchor, constant: Metrics.top),
            tabTrack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Metrics.side),
            tabTrack.heightAnchor.constraint(equalToConstant: Metrics.buttonHeight),

            tabRow.topAnchor.constraint(equalTo: tabTrack.topAnchor, constant: Metrics.trackPadding),
            tabRow.bottomAnchor.constraint(equalTo: tabTrack.bottomAnchor, constant: -Metrics.trackPadding),
            tabRow.leadingAnchor.constraint(equalTo: tabTrack.leadingAnchor, constant: Metrics.trackPadding),
            tabRow.trailingAnchor.constraint(equalTo: tabTrack.trailingAnchor, constant: -Metrics.trackPadding),

            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Metrics.side),
            titleLabel.centerYAnchor.constraint(equalTo: tabTrack.centerYAnchor),

            childContainer.topAnchor.constraint(equalTo: tabTrack.bottomAnchor, constant: Metrics.bottom),
            childContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            childContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            childContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            tabGuide.topAnchor.constraint(equalTo: tabTrack.bottomAnchor),
            tabGuide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabGuide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabGuide.heightAnchor.constraint(equalToConstant: Metrics.bottom),
        ])
        updateTabGuide()

        show(.now)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateClock()
        startClockTimer()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        clockTimer?.invalidate()
        clockTimer = nil
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if pendingTabFocus, let button = tabButtons[selectedTab] { return [button] }
        return [activeChild].compactMap { $0 }
    }

    /// Up from a page must land on the chosen tab. If the engine instead picks
    /// another segment (the nearest one geometrically), refuse and redirect.
    override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool {
        if let next = context.nextFocusedView as? TabSegmentView,
           let chosen = tabButtons[selectedTab], next !== chosen,
           tabButtons.values.contains(next) {
            let fromTab = (context.previouslyFocusedView as? TabSegmentView).map { tabButtons.values.contains($0) } ?? false
            if !fromTab {
                DispatchQueue.main.async { [weak self] in self?.focusTabs() }
                return false
            }
        }
        return super.shouldUpdateFocus(in: context)
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        // On a tab the guide carries Down into the page; on the page it
        // carries Up back to the chosen tab.
        let onTab = (context.nextFocusedView as? TabSegmentView).map { segment in tabButtons.values.contains(segment) } ?? false
        if onTab != focusIsOnTab {
            focusIsOnTab = onTab
            updateTabGuide()
        }
    }

    // MARK: - Tabs

    private func makeTabButton(_ tab: Tab) -> TabSegmentView {
        let segment = TabSegmentView(title: tab.title)
        segment.addAction(UIAction { [weak self] _ in self?.select(tab) }, for: .primaryActionTriggered)
        segment.translatesAutoresizingMaskIntoConstraints = false
        return segment
    }

    /// Title and the time, to the minute.
    private func updateClock() {
        let time = Date().formatted(Date.FormatStyle().hour().minute())
        titleLabel.text = "\(String(localized: "Live TV")) \u{00B7} \(time)"
    }

    private func startClockTimer() {
        clockTimer?.invalidate()
        let nextMinute = Calendar.current.nextDate(after: Date(), matching: DateComponents(second: 0),
                                                   matchingPolicy: .nextTime) ?? Date().addingTimeInterval(60)
        let timer = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateClock() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    /// Up from the page, sent to the chosen tab.
    private func focusTabs() {
        pendingTabFocus = true
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
        pendingTabFocus = false
    }

    /// A chosen tab: show its page and move focus into it.
    private func select(_ tab: Tab) {
        let changed = tab != selectedTab
        if changed { show(tab) }
        pendingChildFocus = true
        view.layoutIfNeeded()
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
        pendingChildFocus = false
    }

    private func page(for tab: Tab) -> UIViewController {
        switch tab {
        case .now:
            return nowViewController
        case .guide:
            if let guideViewController { return guideViewController }
            let controller = makeGuide()
            guideViewController = controller
            return controller
        case .search:
            if let searchViewController { return searchViewController }
            let controller = LiveGuideSearchViewController(sourceIdFilter: sourceIdFilter) { [weak self] channel in
                self?.watchFromSearch(channel)
            }
            searchViewController = controller
            return controller
        }
    }

    private func show(_ tab: Tab) {
        selectedTab = tab
        for (key, button) in tabButtons { button.isChosen = key == tab }

        let next = page(for: tab)
        if let old = activeChild, old !== next {
            old.willMove(toParent: nil)
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        if next.parent !== self {
            addChild(next)
            next.view.frame = childContainer.bounds
            next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            childContainer.addSubview(next.view)
            next.didMove(toParent: self)
        }
        activeChild = next
        updateTabGuide()
    }

    /// Where Down from a tab goes: the corner player when the Now page shows
    /// one, otherwise the page's own preferred focus (what choosing the tab does).
    private func pageEntryTarget() -> UIFocusEnvironment? {
        if selectedTab == .now, let corner = nowViewController.cornerPlayerFocusTarget { return corner }
        return activeChild
    }

    private func updateTabGuide() {
        guard let button = tabButtons[selectedTab] else { return }
        tabTrack.preferredSegment = button
        if focusIsOnTab, let target = pageEntryTarget() {
            tabGuide.preferredFocusEnvironments = [target]
        } else {
            tabGuide.preferredFocusEnvironments = [button]
        }
    }

    /// Watch from a search hit plays on the Now page, as a tile there would:
    /// that page owns the player, the corner player and the way back.
    private func watchFromSearch(_ channel: UnifiedChannel) {
        show(.now)
        view.layoutIfNeeded()
        DispatchQueue.main.async { [weak self] in
            self?.nowViewController.play(channel)
        }
    }
}
