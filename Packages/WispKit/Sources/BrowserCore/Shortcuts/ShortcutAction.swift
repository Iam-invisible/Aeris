import Foundation

/// A menu command whose shortcut can be changed in Settings ▸ Shortcuts. Editing basics (Copy, Paste,
/// Undo) and Quit keep their usual keys (`ShortcutMap.reserved`).
public enum ShortcutAction: String, Codable, CaseIterable, Sendable, Identifiable {
    // File
    case newTab, newWindow, newPrivateWindow, openLocation, reopenClosedTab, openInWispWindow, closeTab, closeWindow
    case makeWebApp, print, screenshotArea, screenshotVisibleArea, screenshotFullPage
    // Edit
    case copyLink, addSelectionToNote, find, findNext, findPrevious
    // View
    case toggleSidebar, lightweightMode, showAllTabs, swapSplitPanes, exitSplitView
    case reload, reloadIgnoringCache, stop, reader, translate, muteTab, pictureInPicture
    case focus, notes, boost, assistant, summarizePage, zoomIn, zoomOut, actualSize, fullScreen
    /// The Tools menu. The case keeps the menu's first name, which changed shortcuts are saved under.
    case quickMenu
    // History and bookmarks
    case back, forward, showHistory, archivedTabs, rewind, clearHistory, cleanUp, bookmark, addToFavorites
    // Spaces
    case newSpace, editSpace, deleteSpace, nextSpace, previousSpace, tidyTabs
    // Window and app
    case nextTab, previousTab, downloads, activityMonitor, passwords, panic

    case showAbout, showSettings, toggleZenMode, showStartPage, openPrivacyCenter
    case openStudentDesk, openCanvas, sendToCanvas, openLiveTabs, pinLiveTab
    case toggleDarkModeForSite, showSoundMixer, toggleDiscreetNotes, toggleSideAppsBar, addPageToSideApps
    case watchPartOfPage, toggleDiscreetChat, quizMe, reviewCards, explainSimply
    case toggleLectureNotes, toggleStudySession, citePage, findDueDates, showCalculator
    case showRightClickOptions, layout1, layout2, layout3, layout4
    case darkMode1, darkMode2, darkMode3
    case newTemporaryIdentity, newTabFolder, restoreWindow, scheduleFile
    case compareTabs, exportWorkspace, importWorkspace, spaceNumber1, spaceNumber2
    case spaceNumber3, spaceNumber4, spaceNumber5, spaceNumber6, spaceNumber7
    case spaceNumber8, spaceNumber9
    case lockNow, renameCurrent, decorateCurrent, pinCurrent, duplicateCurrent
    case closeDuplicates, sortByDomain, sortByAge, sortByNewest, sortByMemory
    case tabNumber1, tabNumber2, tabNumber3, tabNumber4, tabNumber5
    case tabNumber6, tabNumber7, tabNumber8, tabNumber9
    case copySelectedList, copySelectedMarkdown

    public var id: String { rawValue }

    /// The menu the command lives in, for grouping in Settings.
    public enum Group: String, CaseIterable, Sendable, Identifiable {
        case file, edit, view, history, spaces, window

        public var id: String { rawValue }
        public var displayName: String {
            switch self {
            case .file: "File"
            case .edit: "Edit"
            case .view: "View"
            case .history: "History and bookmarks"
            case .spaces: "Spaces"
            case .window: "Window"
            }
        }
    }

    public var group: Group {
        switch self {
        case .showAbout, .showSettings, .toggleZenMode, .showStartPage, .openPrivacyCenter: .view
        case .openStudentDesk, .openCanvas, .sendToCanvas, .openLiveTabs, .pinLiveTab: .view
        case .toggleDarkModeForSite, .showSoundMixer, .toggleDiscreetNotes, .toggleSideAppsBar, .addPageToSideApps: .view
        case .watchPartOfPage, .toggleDiscreetChat, .quizMe, .reviewCards, .explainSimply: .view
        case .toggleLectureNotes, .toggleStudySession, .citePage, .findDueDates, .showCalculator: .view
        case .showRightClickOptions, .layout1, .layout2, .layout3, .layout4: .view
        case .darkMode1, .darkMode2, .darkMode3: .view
        case .newTemporaryIdentity, .newTabFolder, .restoreWindow, .scheduleFile: .file
        case .compareTabs, .exportWorkspace, .importWorkspace, .spaceNumber1, .spaceNumber2: .spaces
        case .spaceNumber3, .spaceNumber4, .spaceNumber5, .spaceNumber6, .spaceNumber7: .spaces
        case .spaceNumber8, .spaceNumber9: .spaces
        case .lockNow, .renameCurrent, .decorateCurrent, .pinCurrent, .duplicateCurrent: .window
        case .closeDuplicates, .sortByDomain, .sortByAge, .sortByNewest, .sortByMemory: .window
        case .tabNumber1, .tabNumber2, .tabNumber3, .tabNumber4, .tabNumber5: .window
        case .tabNumber6, .tabNumber7, .tabNumber8, .tabNumber9: .window
        case .copySelectedList, .copySelectedMarkdown: .edit
        case .newTab, .newWindow, .newPrivateWindow, .openLocation, .reopenClosedTab, .openInWispWindow, .closeTab,
             .closeWindow, .makeWebApp, .print, .screenshotArea, .screenshotVisibleArea, .screenshotFullPage: .file
        case .copyLink, .addSelectionToNote, .find, .findNext, .findPrevious: .edit
        case .toggleSidebar, .lightweightMode, .showAllTabs, .swapSplitPanes, .exitSplitView, .reload,
             .reloadIgnoringCache, .stop, .reader, .translate, .muteTab, .pictureInPicture, .focus, .notes, .boost,
             .assistant, .summarizePage, .zoomIn, .zoomOut, .actualSize, .fullScreen, .quickMenu: .view
        case .back, .forward, .showHistory, .archivedTabs, .rewind, .clearHistory, .cleanUp, .bookmark, .addToFavorites: .history
        case .newSpace, .editSpace, .deleteSpace, .nextSpace, .previousSpace, .tidyTabs: .spaces
        case .nextTab, .previousTab, .downloads, .activityMonitor, .passwords, .panic: .window
        }
    }

    /// The command's name, as in its menu (without "…").
    public var title: String {
        switch self {
        case .showAbout: "About \(Brand.name)"
        case .showSettings: "Settings"
        case .toggleZenMode: "Zen Mode"
        case .showStartPage: "Start Page"
        case .openPrivacyCenter: "Privacy Center"
        case .openStudentDesk: "Student Desk"
        case .openCanvas: "Canvas"
        case .sendToCanvas: "Add Page to Canvas"
        case .openLiveTabs: "Live Tabs"
        case .pinLiveTab: "Pin Live Tab"
        case .toggleDarkModeForSite: "Toggle dark mode on site"
        case .showSoundMixer: "Sound Mixer"
        case .toggleDiscreetNotes: "Discreet Notes"
        case .toggleSideAppsBar: "Hide Side Apps Bar"
        case .addPageToSideApps: "Add Page to Side Apps"
        case .watchPartOfPage: "Watch Part of Page"
        case .toggleDiscreetChat: "Discreet Chat"
        case .quizMe: "Quiz Me on This Page"
        case .reviewCards: "Review Cards"
        case .explainSimply: "Explain Simply"
        case .toggleLectureNotes: "Lecture Notes"
        case .toggleStudySession: "Start Study Session"
        case .citePage: "Cite This Page"
        case .findDueDates: "Find Due Dates"
        case .showCalculator: "Calculator"
        case .showRightClickOptions: "Customize Right-Click Menu"
        case .layout1: "Sidebar left"
        case .layout2: "Sidebar right"
        case .layout3: "Compact top"
        case .layout4: "Compact bottom"
        case .darkMode1: "Dark mode off"
        case .darkMode2: "Always dark"
        case .darkMode3: "Follow system appearance"
        case .newTemporaryIdentity: "New Temporary Identity"
        case .newTabFolder: "New Tab Folder"
        case .restoreWindow: "Reopen Closed Window"
        case .scheduleFile: "Schedule Downloads"
        case .compareTabs: "Compare Tabs"
        case .exportWorkspace: "Export Space"
        case .importWorkspace: "Import Space"
        case .spaceNumber1: "Space 1"
        case .spaceNumber2: "Space 2"
        case .spaceNumber3: "Space 3"
        case .spaceNumber4: "Space 4"
        case .spaceNumber5: "Space 5"
        case .spaceNumber6: "Space 6"
        case .spaceNumber7: "Space 7"
        case .spaceNumber8: "Space 8"
        case .spaceNumber9: "Space 9"
        case .lockNow: "Lock Now"
        case .renameCurrent: "Rename Tab"
        case .decorateCurrent: "Tab Icon and Color"
        case .pinCurrent: "Pin or Unpin Tab"
        case .duplicateCurrent: "Duplicate Tab"
        case .closeDuplicates: "Close Duplicate Tabs"
        case .sortByDomain: "Sort tabs · Domain"
        case .sortByAge: "Sort tabs · Oldest First"
        case .sortByNewest: "Sort tabs · Newest First"
        case .sortByMemory: "Sort tabs · Most Memory"
        case .tabNumber1: "Select tab 1"
        case .tabNumber2: "Select tab 2"
        case .tabNumber3: "Select tab 3"
        case .tabNumber4: "Select tab 4"
        case .tabNumber5: "Select tab 5"
        case .tabNumber6: "Select tab 6"
        case .tabNumber7: "Select tab 7"
        case .tabNumber8: "Select tab 8"
        case .tabNumber9: "Select last tab"
        case .copySelectedList: "Copy Tabs as List"
        case .copySelectedMarkdown: "Copy Tabs as Markdown"
        case .newTab: "New tab"
        case .newWindow: "New window"
        case .newPrivateWindow: "New private window"
        case .openLocation: "Open location"
        case .reopenClosedTab: "Reopen closed tab"
        case .openInWispWindow: "Open in \(Brand.name) window"
        case .closeTab: "Close tab"
        case .closeWindow: "Close window"
        case .makeWebApp: "Make web app"
        case .print: "Print"
        case .screenshotArea: "Screenshot of an area"
        case .screenshotVisibleArea: "Screenshot of the visible area"
        case .screenshotFullPage: "Screenshot of the full page"
        case .copyLink: "Copy link"
        case .addSelectionToNote: "Add selection to note"
        case .find: "Find"
        case .findNext: "Find next"
        case .findPrevious: "Find previous"
        case .toggleSidebar: "Show or hide the sidebar"
        case .lightweightMode: "Lightweight Mode"
        case .showAllTabs: "Show all tabs"
        case .swapSplitPanes: "Swap split panes"
        case .exitSplitView: "Exit split view"
        case .reload: "Reload page"
        case .reloadIgnoringCache: "Reload ignoring cache"
        case .stop: "Stop loading"
        case .reader: "Reader"
        case .translate: "Translate page"
        case .muteTab: "Mute tab"
        case .pictureInPicture: "Picture in picture"
        case .focus: "Focus"
        case .notes: "Notes"
        case .boost: "Boost this site"
        case .assistant: "Assistant"
        case .summarizePage: "Summarize page"
        case .zoomIn: "Zoom in"
        case .zoomOut: "Zoom out"
        case .actualSize: "Actual size"
        case .fullScreen: "Full screen"
        case .quickMenu: "Tools menu"
        case .back: "Back"
        case .forward: "Forward"
        case .showHistory: "Show all history"
        case .archivedTabs: "Archived tabs"
        case .rewind: "Rewind"
        case .clearHistory: "Clear history"
        case .cleanUp: "Clean up"
        case .bookmark: "Bookmark this page"
        case .addToFavorites: "Add to favorites"
        case .newSpace: "New Space"
        case .editSpace: "Edit Space"
        case .deleteSpace: "Delete Space"
        case .nextSpace: "Next Space"
        case .previousSpace: "Previous Space"
        case .tidyTabs: "Tidy tabs"
        case .nextTab: "Next tab"
        case .previousTab: "Previous tab"
        case .downloads: "Downloads"
        case .activityMonitor: "Activity Monitor"
        case .passwords: "Passwords"
        case .panic: "Panic button"
        }
    }

    /// The feature the command belongs to, so Settings can hide it while that feature is off.
    public var feature: BrowserFeature? {
        switch self {
        case .showSoundMixer: .media
        case .toggleDiscreetNotes: .notes
        case .toggleSideAppsBar: .sideApps
        case .addPageToSideApps: .sideApps
        case .watchPartOfPage: .pageWatch
        case .toggleDiscreetChat: .assistant
        case .quizMe: .quiz
        case .reviewCards: .quiz
        case .explainSimply: .explainSimply
        case .toggleLectureNotes: .lectureMode
        case .toggleStudySession: .studySessions
        case .compareTabs: .assistant
        case .toggleDarkModeForSite: .darkMode
        case .darkMode1: .darkMode
        case .darkMode2: .darkMode
        case .darkMode3: .darkMode
        case .makeWebApp: .webApps
        case .screenshotArea, .screenshotVisibleArea, .screenshotFullPage: .screenshots
        case .addSelectionToNote, .notes: .notes
        case .reader: .reader
        case .translate: .translate
        case .muteTab, .pictureInPicture: .media
        case .focus: .focus
        case .boost: .boosts
        case .assistant, .summarizePage, .tidyTabs: .assistant
        case .passwords: .passwords
        default: nil
        }
    }
}
