import Foundation

class MockEngineDelegate: InputEngineDelegate {
    var composingUpdates: [String] = []
    var candidateUpdates: [[String]] = []
    var commits: [String] = []
    var commitPairs: [(String, String)] = []
    var clearCount = 0
    var toasts: [String] = []
    var deleteBackCount = 0
    var pastedTexts: [String] = []
    var codeHints: [String] = []
    var learned: [CodeCoach.Lesson] = []
    var helperRequests: [HelperLink.Signal] = []

    func engineDidUpdateComposing(_ text: String) { composingUpdates.append(text) }
    func engineDidUpdateCandidates(_ candidates: [String]) { candidateUpdates.append(candidates) }
    func engineDidCommit(_ text: String) { commits.append(text) }
    func engineDidCommitPair(_ left: String, _ right: String) { commitPairs.append((left, right)) }
    func engineDidClearComposing() { clearCount += 1 }
    func engineDidShowToast(_ text: String) { toasts.append(text) }
    func engineDidShowCodeHint(_ text: String, duration: Double) { codeHints.append(text) }
    func engineDidCoach(_ lesson: CodeCoach.Lesson) {
        if case .shorter(let text, let code) = lesson { codeHints.append("\(text) → \(code)") } else { learned.append(lesson) }
    }
    func engineDidDeleteBack() { deleteBackCount += 1 }
    func engineDidRequestHelper(_ signal: HelperLink.Signal) { helperRequests.append(signal) }
    func engineDidPasteText(_ text: String) { pastedTexts.append(text) }

    func reset() {
        composingUpdates = []; candidateUpdates = []; commits = []
        commitPairs = []; clearCount = 0; toasts = []; deleteBackCount = 0
    }
}
