import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import 'assessment_models.dart';

class AssessmentRemoteDataSource {
  AssessmentRemoteDataSource(this._api);

  final ApiClient _api;

  Future<List<QuizModel>> getQuizzes(String courseId) {
    return _api.getData(
      '/courses/$courseId/quizzes',
      parser: (data) => (data as List)
          .whereType<Map>()
          .map((e) => QuizModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<QuizAttemptModel> startOrResumeAttempt(String quizId) {
    return _api.postData(
      '/quizzes/$quizId/attempts',
      parser: (data) =>
          QuizAttemptModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<QuizAttemptModel> getAttempt(String attemptId) {
    return _api.getData(
      '/attempts/$attemptId',
      parser: (data) =>
          QuizAttemptModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<void> saveAnswers({
    required String attemptId,
    required Map<String, List<int>> answers,
  }) {
    final payload = answers.entries
        .map((e) => {'questionId': e.key, 'selected': e.value})
        .toList();
    return _api.putData<void>(
      '/attempts/$attemptId/answers',
      body: {'answers': payload},
      parser: (_) {},
    );
  }

  Future<QuizAttemptModel> submitAttempt({
    required String attemptId,
    required Map<String, List<int>> answers,
  }) {
    final payload = answers.entries
        .map((e) => {'questionId': e.key, 'selected': e.value})
        .toList();
    return _api.postData(
      '/attempts/$attemptId/submit',
      body: {'answers': payload},
      parser: (data) =>
          QuizAttemptModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<AssignmentModel>> getAssignments(String courseId) {
    return _api.getData(
      '/courses/$courseId/assignments',
      parser: (data) => (data as List)
          .whereType<Map>()
          .map((e) => AssignmentModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<AssignmentModel> getAssignment(String assignmentId) {
    return _api.getData(
      '/assignments/$assignmentId',
      parser: (data) =>
          AssignmentModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<SubmissionModel> submitAssignment({
    required String assignmentId,
    String? text,
    File? file,
    ProgressCallback? onSendProgress,
  }) async {
    final map = <String, dynamic>{};
    if (text != null && text.trim().isNotEmpty) {
      map['text'] = text.trim();
    }
    if (file != null) {
      final name = file.path.split(Platform.pathSeparator).last;
      map['file'] = await MultipartFile.fromFile(file.path, filename: name);
    }
    return _api.uploadMultipart(
      '/assignments/$assignmentId/submission',
      formData: FormData.fromMap(map),
      onSendProgress: onSendProgress,
      parser: (data) =>
          SubmissionModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }
}
