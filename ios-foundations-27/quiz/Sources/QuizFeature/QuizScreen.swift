import SwiftUI

public struct QuizScreen: View {
    @State private var quizListMachine: QuizListMachine

    public init() {
        self.init(quizListMachine: QuizListMachine())
    }

    fileprivate init(quizListMachine: QuizListMachine) {
        _quizListMachine = State(initialValue: quizListMachine)
    }

    public var body: some View {
        NavigationStack {
            Group {
                switch quizListMachine.state {
                case .idle, .loading:
                    ProgressView("Loading quizzes…")
                case .loaded(let quizMachines) where quizMachines.isEmpty:
                    ContentUnavailableView("No Quizzes", systemImage: "list.bullet")
                case .loaded(let quizMachines):
                    List(quizMachines) { quizMachine in
                        NavigationLink {
                            QuizQuestionScreen(quizMachine: Binding {
                                if case .loaded(let currentQuizzes) = quizListMachine.state,
                                   let currentQuiz = currentQuizzes.first(where: { $0.id == quizMachine.id }) {
                                    return currentQuiz
                                }
                                return quizMachine
                            } set: { updatedQuiz in
                                quizListMachine.send(.quizUpdated(updatedQuiz))
                            })
                        } label: {
                            Text(quizMachine.quiz.title)
                        }
                    }
                case .failed(let failure):
                    ContentUnavailableView(
                        "Couldn’t Load Quizzes",
                        systemImage: "exclamationmark.triangle",
                        description: Text(failure.message)
                    )
                }
            }
            .navigationTitle("Quiz Time")
        }
        .task {
            await quizListMachine.load()
        }
    }
}

#Preview("Bundled Quizzes") {
    QuizScreen()
}

#Preview("Loading") {
    QuizScreen(quizListMachine: QuizListMachine(state: .loading))
}

#Preview("Load Error") {
    QuizScreen(quizListMachine: QuizListMachine(state: .failed(.missingResource)))
}
