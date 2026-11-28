import Foundation
import Observation

@MainActor
@Observable
final class QuizListMachine {
    enum State {
        case idle
        case loading
        case loaded([QuizMachine])
        case failed(LoadFailure)
    }

    nonisolated enum LoadFailure: Error {
        case missingResource
        case unreadableResource(any Error)
        case invalidQuizData(any Error)

        var message: String {
            switch self {
            case .missingResource: "The bundled quiz data file is missing."
            case .unreadableResource(let error): "The quiz data could not be read: \(error.localizedDescription)"
            case .invalidQuizData(let error): "The quiz data could not be decoded: \(error.localizedDescription)"
            }
        }
    }

    nonisolated enum Event: Sendable {
        case loadRequested
        case loadSucceeded([QuizMachine.Quiz])
        case loadFailed(LoadFailure)
        case quizUpdated(QuizMachine)
    }

    private(set) var state: State

    init(state: State = .idle) {
        self.state = state
    }

    func send(_ event: Event) {
        state = Self.transition(from: state, on: event)
    }

    static func transition(from state: State, on event: Event) -> State {
        switch (state, event) {
        case (.idle, .loadRequested):
            return .loading
        case let (.loading, .loadSucceeded(quizzes)):
            return .loaded(quizzes.map(QuizMachine.init(quiz:)))
        case let (.loading, .loadFailed(failure)):
            return .failed(failure)
        case let (.loaded(quizMachines), .quizUpdated(updatedQuiz)):
            return .loaded(quizMachines.map { $0.id == updatedQuiz.id ? updatedQuiz : $0 })
        default:
            return state
        }
    }

    func load(from resourceURL: URL? = Bundle.module.url(forResource: "data", withExtension: "json")) async {
        guard case .idle = state else { return }
        send(.loadRequested)
        send(await Self.readQuizzes(from: resourceURL))
    }

    @concurrent
    private static func readQuizzes(from resourceURL: URL?) async -> Event {
        guard let resourceURL else { return .loadFailed(.missingResource) }
        let resourceData: Data
        do {
            resourceData = try Data(contentsOf: resourceURL)
        } catch {
            return .loadFailed(.unreadableResource(error))
        }
        do {
            return .loadSucceeded(try JSONDecoder().decode([QuizMachine.Quiz].self, from: resourceData))
        } catch {
            return .loadFailed(.invalidQuizData(error))
        }
    }

    nonisolated struct QuizMachine: Identifiable, Sendable {
        nonisolated struct Quiz: Decodable, Sendable {
            let id: String
            let title: String
            let imageName: String
            let questions: [Question]
        }

        nonisolated struct Question: Decodable, Sendable {
            enum AnswerType: String, Decodable, Sendable {
                case multipleChoice
                case trueFalse
                case textEntry
            }

            private enum CodingKeys: String, CodingKey {
                case answerType = "type"
                case questionText = "text"
                case answers
                case correctAnswer
            }

            let answerType: AnswerType
            let questionText: String
            let answers: [String]
            let correctAnswer: String
        }

        enum State: Equatable {
            case answering(questionIndex: Int)
            case finished
        }

        enum Event {
            case answerSubmitted(questionIndex: Int, answer: String)
        }

        let quiz: Quiz
        private(set) var state: State
        var id: String { quiz.id }

        init(quiz: Quiz) {
            self.quiz = quiz
            state = quiz.questions.isEmpty ? .finished : .answering(questionIndex: 0)
        }

        func transition(_ event: Event) -> Self {
            var nextMachine = self
            switch (state, event) {
            case let (.answering(questionIndex), .answerSubmitted(submittedIndex, answer))
                where submittedIndex == questionIndex:
                let question = quiz.questions[questionIndex]
                let isValidAnswer = switch question.answerType {
                case .multipleChoice, .trueFalse: question.answers.contains(answer)
                case .textEntry: !answer.allSatisfy(\.isWhitespace)
                }
                guard isValidAnswer else { return self }
                let nextQuestionIndex = questionIndex + 1
                nextMachine.state = quiz.questions.indices.contains(nextQuestionIndex)
                    ? .answering(questionIndex: nextQuestionIndex)
                    : .finished
            default:
                break
            }
            return nextMachine
        }
    }
}
