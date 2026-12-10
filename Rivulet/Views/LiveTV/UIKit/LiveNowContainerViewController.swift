// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowContainerViewController.swift
//  Rivulet
//
//  The Live TV "Now" layout: a row of three tabs (Now, TV Guide, Search) over
//  the page each one shows. Always opens on Now. The guide is the existing
//  SwiftUI page, handed in as a whole-page child so this file stays UIKit.
//

import UIKit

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

    private let tabRow = UIStackView()
    private var tabButtons: [Tab: UIButton] = [:]
    private let childContainer = UIView()
    /// Sits across the page under the tab row, so Up from a tile far to the
    /// right still lands on the row (whose buttons sit at the left). Off while
    /// a tab has focus (see `didUpdateFocus`).
    private let tabGuide = UIFocusGuide()

    private lazy var nowViewController = LiveNowViewController(sourceIdFilter: sourceIdFilter)
    private var guideViewController: UIViewController?
    private var searchViewController: LiveGuideSearchViewController?

    private var selectedTab: Tab = .now
    private var activeChild: UIViewController?
    /// A tab was just chosen: focus goes into its page, once.
    private var pendingChildFocus = false

    private enum Metrics {
        static let side: CGFloat = MediaRowMetrics.rowLeading
        static let top: CGFloat = 20
        static let buttonHeight: CGFloat = 66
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

        tabRow.axis = .horizontal
        tabRow.spacing = 16
        tabRow.alignment = .center
        tabRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabRow)
        for tab in Tab.allCases {
            let button = makeTabButton(tab)
            tabButtons[tab] = button
            tabRow.addArrangedSubview(button)
        }

        childContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(childContainer)

        view.addLayoutGuide(tabGuide)

        NSLayoutConstraint.activate([
            tabRow.topAnchor.constraint(equalTo: view.topAnchor, constant: Metrics.top),
            tabRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Metrics.side),

            childContainer.topAnchor.constraint(equalTo: tabRow.bottomAnchor, constant: Metrics.bottom),
            childContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            childContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            childContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            tabGuide.topAnchor.constraint(equalTo: tabRow.bottomAnchor),
            tabGuide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabGuide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabGuide.heightAnchor.constraint(equalToConstant: Metrics.bottom),
        ])
        updateTabGuide()

        show(.now)
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [activeChild].compactMap { $0 }
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        // The guide only catches Up from the page. On a tab it would catch
        // Down and hand focus straight back to the tab.
        let onTab = (context.nextFocusedView as? UIButton).map { button in tabButtons.values.contains(button) } ?? false
        tabGuide.isEnabled = !onTab
    }

    // MARK: - Tabs

    private func makeTabButton(_ tab: Tab) -> UIButton {
        let button = UIButton(type: .system)
        button.configurationUpdateHandler = { button in
            var configuration = button.isSelected ? UIButton.Configuration.filled() : UIButton.Configuration.gray()
            configuration.title = tab.title
            configuration.cornerStyle = .capsule
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 32, bottom: 12, trailing: 32)
            configuration.baseForegroundColor = button.isSelected ? .black : .white
            if button.isSelected { configuration.baseBackgroundColor = .white }
            button.configuration = configuration
        }
        button.addAction(UIAction { [weak self] _ in self?.select(tab) }, for: .primaryActionTriggered)
        button.heightAnchor.constraint(equalToConstant: Metrics.buttonHeight).isActive = true
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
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
        for (key, button) in tabButtons { button.isSelected = key == tab }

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

    private func updateTabGuide() {
        if let button = tabButtons[selectedTab] {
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
