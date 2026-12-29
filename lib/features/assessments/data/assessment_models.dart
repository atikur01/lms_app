class QuizModel {
  const QuizModel({
    required this.id,
    required this.courseId,
    required this.title,
    required this.description,
    required this.timeLimitSeconds,
    required this.passPercent,
    required this.maxAttempts,
    required this.questionCount,
    required this.totalPoints,
    required this.attemptsUsed,
    required this.bestPercent,
    required this.passed,
  });

  final String id;
  final String courseId;
  final String title;
  final String description;
  final int? timeLimitSeconds;
  final int passPercent;
  final int? maxAttempts;
  final int questionCount;
  final int totalPoints;
  final int attemptsUsed;
  final int? bestPercent;
  final bool passed;

  bool get hasAttemptsLeft =>
      maxAttempts == null || attemptsUsed < maxAttempts!;

  factory QuizModel.fromJson(Map<String, dynamic> json) {
    return QuizModel(
      id: (json['id'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      timeLimitSeconds: (json['timeLimitSeconds'] as num?)?.toInt(),
      passPercent: (json['passPercent'] as num?)?.toInt() ?? 60,
      maxAttempts: (json['maxAttempts'] as num?)?.toInt(),
      questionCount: (json['questionCount'] as num?)?.toInt() ?? 0,
      totalPoints: (json['totalPoints'] as num?)?.toInt() ?? 0,
      attemptsUsed: (json['attemptsUsed'] as num?)?.toInt() ?? 0,
      bestPercent: (json['bestPercent'] as num?)?.toInt(),
      passed: json['passed'] == true,
    );
  }
}

class QuizQuestionModel {
  const QuizQuestionModel({
    required this.id,
    required this.text,
    required this.options,
    required this.points,
    required this.isMultiple,
    this.correct,
    this.explanation,
  });

  final String id;
  final String text;
  final List<String> options;
  final int points;
  final bool isMultiple;
  final List<int>? correct;
  final String? explanation;

  factory QuizQuestionModel.fromJson(Map<String, dynamic> json) {
    return QuizQuestionModel(
      id: (json['id'] ?? '').toString(),
      text: (json['text'] ?? '').toString(),
      options: (json['options'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      points: (json['points'] as num?)?.toInt() ?? 1,
      isMultiple: json['isMultiple'] == true,
      correct: (json['correct'] as List?)
          ?.map((e) => (e as num).toInt())
          .toList(),
      explanation: json['explanation']?.toString(),
    );
  }
}

class QuizAttemptModel {
  const QuizAttemptModel({
    required this.id,
    required this.quizId,
    required this.status,
    required this.startedAt,
    required this.expiresAt,
    required this.submittedAt,
    required this.serverTime,
    required this.score,
    required this.totalPoints,
    required this.percent,
    required this.passed,
    required this.answers,
    required this.questions,
  });

  final String id;
  final String quizId;
  final String status;
  final DateTime startedAt;
  final DateTime? expiresAt;
  final DateTime? submittedAt;
  final DateTime serverTime;
  final int? score;
  final int totalPoints;
  final int? percent;
  final bool? passed;
  final Map<String, List<int>> answers;
  final List<QuizQuestionModel> questions;

  bool get isSubmitted => status == 'submitted';

  factory QuizAttemptModel.fromJson(Map<String, dynamic> json) {
    final answersMap = <String, List<int>>{};
    for (final raw in (json['answers'] as List? ?? const [])) {
      if (raw is Map) {
        final qid = (raw['questionId'] ?? '').toString();
        final selected = (raw['selected'] as List? ?? const [])
            .map((e) => (e as num).toInt())
            .toList();
        answersMap[qid] = selected;
      }
    }
    return QuizAttemptModel(
      id: (json['id'] ?? '').toString(),
      quizId: (json['quizId'] ?? '').toString(),
      status: (json['status'] ?? 'in_progress').toString(),
      startedAt:
          DateTime.tryParse((json['startedAt'] ?? '').toString()) ??
          DateTime.now(),
      expiresAt: DateTime.tryParse((json['expiresAt'] ?? '').toString()),
      submittedAt: DateTime.tryParse((json['submittedAt'] ?? '').toString()),
      serverTime:
          DateTime.tryParse((json['serverTime'] ?? '').toString()) ??
          DateTime.now(),
      score: (json['score'] as num?)?.toInt(),
      totalPoints: (json['totalPoints'] as num?)?.toInt() ?? 0,
      percent: (json['percent'] as num?)?.toInt(),
      passed: json['passed'] as bool?,
      answers: answersMap,
      questions: (json['questions'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (e) => QuizQuestionModel.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList(),
    );
  }
}

class SubmissionModel {
  const SubmissionModel({
    required this.id,
    required this.assignmentId,
    required this.userId,
    required this.userName,
    required this.text,
    required this.fileName,
    required this.fileSizeBytes,
    required this.fileUrl,
    required this.submittedAt,
    required this.isLate,
    required this.status,
    required this.score,
    required this.feedback,
    required this.gradedAt,
  });

  final String id;
  final String assignmentId;
  final String userId;
  final String userName;
  final String? text;
  final String? fileName;
  final int? fileSizeBytes;
  final String? fileUrl;
  final DateTime submittedAt;
  final bool isLate;
  final String status;
  final int? score;
  final String? feedback;
  final DateTime? gradedAt;

  bool get isGraded => status == 'graded';

  factory SubmissionModel.fromJson(Map<String, dynamic> json) {
    return SubmissionModel(
      id: (json['id'] ?? '').toString(),
      assignmentId: (json['assignmentId'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      userName: (json['userName'] ?? '').toString(),
      text: json['text']?.toString(),
      fileName: json['fileName']?.toString(),
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt(),
      fileUrl: json['fileUrl']?.toString(),
      submittedAt:
          DateTime.tryParse((json['submittedAt'] ?? '').toString()) ??
          DateTime.now(),
      isLate: json['isLate'] == true,
      status: (json['status'] ?? 'submitted').toString(),
      score: (json['score'] as num?)?.toInt(),
      feedback: json['feedback']?.toString(),
      gradedAt: DateTime.tryParse((json['gradedAt'] ?? '').toString()),
    );
  }
}

class AssignmentModel {
  const AssignmentModel({
    required this.id,
    required this.courseId,
    required this.title,
    required this.instructions,
    required this.maxScore,
    required this.dueAt,
    required this.mySubmission,
  });

  final String id;
  final String courseId;
  final String title;
  final String instructions;
  final int maxScore;
  final DateTime? dueAt;
  final SubmissionModel? mySubmission;

  bool get isPastDue => dueAt != null && DateTime.now().isAfter(dueAt!);

  factory AssignmentModel.fromJson(Map<String, dynamic> json) {
    final subMap = json['mySubmission'];
    return AssignmentModel(
      id: (json['id'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      instructions: (json['instructions'] ?? '').toString(),
      maxScore: (json['maxScore'] as num?)?.toInt() ?? 100,
      dueAt: DateTime.tryParse((json['dueAt'] ?? '').toString()),
      mySubmission: subMap is Map
          ? SubmissionModel.fromJson(Map<String, dynamic>.from(subMap))
          : null,
    );
  }
}
