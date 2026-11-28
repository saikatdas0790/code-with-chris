import Foundation
import Testing
@testable import QuizFeature

@MainActor
struct QuizMachineTests {
    private let questions: [QuizListMachine.QuizMachine.Question] = [
        .init(answerType: .multipleChoice, questionText: "First question", answers: ["A", "B"], correctAnswer: "A"),
        .init(answerType: .multipleChoice, questionText: "Second question", answers: ["A", "C"], correctAnswer: "C"),
    ]

    @Test func progressingOneQuizLeavesOtherQuizzesUntouched() throws {
        let quizListMachine = QuizListMachine()
        quizListMachine.send(.loadRequested)
        quizListMachine.send(.loadSucceeded([
            .init(id: "first", title: "First Quiz", imageName: "", questions: questions),
            .init(id: "second", title: "Second Quiz", imageName: "", questions: questions),
        ]))
        guard case .loaded(let quizMachines) = quizListMachine.state else {
            Issue.record("Expected loaded quizzes")
            return
        }

        let firstQuiz = try #require(quizMachines.first)
        let updatedQuiz = firstQuiz.transition(
            .answerSubmitted(questionIndex: 0, answer: "B")
        )
        quizListMachine.send(.quizUpdated(updatedQuiz))
        guard case .loaded(let updatedQuizzes) = quizListMachine.state else {
            Issue.record("Expected quizzes to remain loaded")
            return
        }

        #expect(updatedQuizzes.map(\.state) == [.answering(questionIndex: 1), .answering(questionIndex: 0)])
    }

    @Test func loadFailureIsOnlyAcceptedWhileLoading() {
        guard case .idle = QuizListMachine.transition(from: .idle, on: .loadSucceeded([])) else {
            Issue.record("A result without a load request must be ignored")
            return
        }
        let loadingState = QuizListMachine.transition(from: .idle, on: .loadRequested)
        guard case .loading = loadingState else {
            Issue.record("Expected loading after requesting quizzes")
            return
        }
        let failedState = QuizListMachine.transition(from: loadingState, on: .loadFailed(.missingResource))
        guard case .failed(.missingResource) = QuizListMachine.transition(from: failedState, on: .loadSucceeded([])) else {
            Issue.record("A late result must not replace the failure")
            return
        }
    }

    @Test func bundledQuizDataDecodesAndTextEntryCanFinishAQuiz() async throws {
        let quizListMachine = QuizListMachine()
        await quizListMachine.load()
        guard case .loaded(let quizMachines) = quizListMachine.state else {
            Issue.record("Expected the machine to load the bundled quizzes")
            return
        }
        let quizzes = quizMachines.map(\.quiz)
        #expect(quizzes.map(\.id) == ["planets", "animals", "geography"])
        let planets = try #require(quizzes.first)
        #expect(planets.questions.map(\.answerType) == [.multipleChoice, .multipleChoice, .multipleChoice, .trueFalse, .textEntry])
        let textQuestion = try #require(planets.questions.last)
        #expect(textQuestion.questionText == "What is the largest planet in our solar system?")
        #expect(textQuestion.answers.isEmpty)
        #expect(textQuestion.correctAnswer == "Jupiter")

        let textQuiz = QuizListMachine.QuizMachine(quiz: .init(
            id: planets.id, title: planets.title, imageName: planets.imageName, questions: [textQuestion]
        ))
        #expect(textQuiz.transition(.answerSubmitted(questionIndex: 0, answer: " \n")).state == .answering(questionIndex: 0))
        #expect(textQuiz.transition(.answerSubmitted(questionIndex: 0, answer: "Jupiter")).state == .finished)
    }

    @Test func missingResourceURLFailsInsteadOfReturningAnEmptyList() async {
        let quizListMachine = QuizListMachine()
        await quizListMachine.load(from: nil)
        guard case .failed(.missingResource) = quizListMachine.state else {
            Issue.record("Expected a missing resource failure")
            return
        }
    }

    @Test func unreadableAndMalformedResourcesReportDifferentFailures() async throws {
        let resourceURL = try #require(Bundle.module.url(forResource: "data", withExtension: "json"))
        let unreadableMachine = QuizListMachine()
        await unreadableMachine.load(from: resourceURL.deletingLastPathComponent())
        guard case .failed(.unreadableResource) = unreadableMachine.state else {
            Issue.record("Expected a resource read failure for a directory URL")
            return
        }

        let malformedMachine = QuizListMachine()
        let malformedURL = try #require(URL(string: "data:application/json,not-json"))
        await malformedMachine.load(from: malformedURL)
        guard case .failed(.invalidQuizData(let decodingError)) = malformedMachine.state else {
            Issue.record("Expected a decoding failure for malformed JSON")
            return
        }
        #expect(decodingError is DecodingError)
    }

    @Test func invalidAndStaleAnswersDoNotAdvanceTheQuiz() {
        let initialMachine = QuizListMachine.QuizMachine(quiz: .init(
            id: "first", title: "First Quiz", imageName: "", questions: questions
        ))
        let invalidAnswer = initialMachine.transition(.answerSubmitted(questionIndex: 0, answer: "C"))
        #expect(invalidAnswer.state == .answering(questionIndex: 0))

        let nextQuestion = initialMachine.transition(.answerSubmitted(questionIndex: 0, answer: "A"))
        let staleAnswer = nextQuestion.transition(.answerSubmitted(questionIndex: 0, answer: "A"))
        #expect(staleAnswer.state == .answering(questionIndex: 1))

        let finished = nextQuestion.transition(.answerSubmitted(questionIndex: 1, answer: "C"))
        #expect(finished.state == .finished)
        #expect(finished.transition(.answerSubmitted(questionIndex: 1, answer: "C")).state == .finished)
    }

    @Test func emptyQuizHasNoActiveQuestion() {
        let emptyQuiz = QuizListMachine.QuizMachine(quiz: .init(
            id: "empty", title: "Empty Quiz", imageName: "", questions: []
        ))

        #expect(emptyQuiz.state == .finished)
        #expect(emptyQuiz.transition(.answerSubmitted(questionIndex: 0, answer: "A")).state == .finished)
    }
}
