class CourseModel {
  const CourseModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.level,
    required this.status,
    required this.thumbnailUrl,
    required this.instructorId,
    required this.instructorName,
    required this.lessonCount,
    required this.studentCount,
    required this.isEnrolled,
    required this.isBookmarked,
    required this.price,
    required this.ratingAverage,
    required this.ratingCount,
    required this.rev,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final String level;
  final String status;
  final String? thumbnailUrl;
  final String instructorId;
  final String instructorName;
  final int lessonCount;
  final int studentCount;
  final bool isEnrolled;
  final bool isBookmarked;
  final int price;
  final double? ratingAverage;
  final int ratingCount;
  final int rev;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isFree => price <= 0;

  CourseModel copyWith({
    bool? isEnrolled,
    bool? isBookmarked,
    int? lessonCount,
    double? ratingAverage,
    int? ratingCount,
  }) {
    return CourseModel(
      id: id,
      title: title,
      description: description,
      category: category,
      level: level,
      status: status,
      thumbnailUrl: thumbnailUrl,
      instructorId: instructorId,
      instructorName: instructorName,
      lessonCount: lessonCount ?? this.lessonCount,
      studentCount: studentCount,
      isEnrolled: isEnrolled ?? this.isEnrolled,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      price: price,
      ratingAverage: ratingAverage ?? this.ratingAverage,
      ratingCount: ratingCount ?? this.ratingCount,
      rev: rev,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    return CourseModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      category: (json['category'] ?? 'General').toString(),
      level: (json['level'] ?? 'beginner').toString(),
      status: (json['status'] ?? 'published').toString(),
      thumbnailUrl: json['thumbnailUrl']?.toString(),
      instructorId: (json['instructorId'] ?? '').toString(),
      instructorName: (json['instructorName'] ?? '').toString(),
      lessonCount: (json['lessonCount'] as num?)?.toInt() ?? 0,
      studentCount: (json['studentCount'] as num?)?.toInt() ?? 0,
      isEnrolled: json['isEnrolled'] == true,
      isBookmarked: json['isBookmarked'] == true,
      price: (json['price'] as num?)?.toInt() ?? 0,
      ratingAverage: (json['ratingAverage'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
      rev: (json['rev'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  factory CourseModel.fromDb(
    Map<String, Object?> row, {
    bool? isEnrolledOverride,
    bool? isBookmarkedOverride,
    int? lessonCountOverride,
  }) {
    final storedLessonCount = (row['lesson_count'] as int?) ?? 0;
    final actualLessonCount = lessonCountOverride ?? 0;
    return CourseModel(
      id: row['id'] as String,
      title: row['title'] as String,
      description: row['description'] as String,
      category: row['category'] as String,
      level: row['level'] as String,
      status: row['status'] as String,
      thumbnailUrl: row['thumbnail_url'] as String?,
      instructorId: row['instructor_id'] as String,
      instructorName: row['instructor_name'] as String,
      lessonCount: actualLessonCount > 0 ? actualLessonCount : storedLessonCount,
      studentCount: (row['student_count'] as int?) ?? 0,
      isEnrolled: isEnrolledOverride ?? ((row['is_enrolled'] as int?) == 1),
      isBookmarked:
          isBookmarkedOverride ?? ((row['is_bookmarked'] as int?) == 1),
      price: (row['price'] as int?) ?? 0,
      ratingAverage: (row['rating_average'] as num?)?.toDouble(),
      ratingCount: (row['rating_count'] as int?) ?? 0,
      rev: (row['rev'] as int?) ?? 0,
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((row['updated_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  Map<String, Object?> toDb() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'category': category,
      'level': level,
      'status': status,
      'thumbnail_url': thumbnailUrl,
      'instructor_id': instructorId,
      'instructor_name': instructorName,
      'lesson_count': lessonCount,
      'student_count': studentCount,
      'is_enrolled': isEnrolled ? 1 : 0,
      'is_bookmarked': isBookmarked ? 1 : 0,
      'price': price,
      'rating_average': ratingAverage,
      'rating_count': ratingCount,
      'rev': rev,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

class LessonModel {
  const LessonModel({
    required this.id,
    required this.courseId,
    required this.title,
    required this.type,
    required this.content,
    required this.mediaId,
    required this.durationSeconds,
    required this.position,
    required this.isPreview,
    required this.isLocked,
    required this.rev,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String courseId;
  final String title;
  final String type;
  final String? content;
  final String? mediaId;
  final int? durationSeconds;
  final int position;
  final bool isPreview;
  final bool isLocked;
  final int rev;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPlayableMedia =>
      type == 'video' || type == 'audio' || type == 'pdf';

  factory LessonModel.fromJson(Map<String, dynamic> json) {
    return LessonModel(
      id: (json['id'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      type: (json['type'] ?? 'article').toString(),
      content: json['content']?.toString(),
      mediaId: json['mediaId']?.toString(),
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      position: (json['position'] as num?)?.toInt() ?? 0,
      isPreview: json['isPreview'] == true,
      isLocked: json['isLocked'] == true,
      rev: (json['rev'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  factory LessonModel.fromDb(Map<String, Object?> row) {
    return LessonModel(
      id: row['id'] as String,
      courseId: row['course_id'] as String,
      title: row['title'] as String,
      type: row['type'] as String,
      content: row['content'] as String?,
      mediaId: row['media_id'] as String?,
      durationSeconds: row['duration_seconds'] as int?,
      position: (row['position'] as int?) ?? 0,
      isPreview: (row['is_preview'] as int?) == 1,
      isLocked: (row['is_locked'] as int?) == 1,
      rev: (row['rev'] as int?) ?? 0,
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((row['updated_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  Map<String, Object?> toDb() {
    return {
      'id': id,
      'course_id': courseId,
      'title': title,
      'type': type,
      'content': content,
      'media_id': mediaId,
      'duration_seconds': durationSeconds,
      'position': position,
      'is_preview': isPreview ? 1 : 0,
      'is_locked': isLocked ? 1 : 0,
      'rev': rev,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

class ProgressModel {
  const ProgressModel({
    required this.id,
    required this.lessonId,
    required this.positionSeconds,
    required this.status,
    required this.rev,
    required this.clientUpdatedAt,
    required this.updatedAt,
  });

  final String id;
  final String lessonId;
  final int positionSeconds;
  final String status;
  final int rev;
  final DateTime clientUpdatedAt;
  final DateTime updatedAt;

  bool get isCompleted => status == 'completed';

  factory ProgressModel.fromJson(Map<String, dynamic> json) {
    return ProgressModel(
      id: (json['id'] ?? '').toString(),
      lessonId: (json['lessonId'] ?? '').toString(),
      positionSeconds: (json['positionSeconds'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? 'in_progress').toString(),
      rev: (json['rev'] as num?)?.toInt() ?? 0,
      clientUpdatedAt:
          DateTime.tryParse((json['clientUpdatedAt'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  factory ProgressModel.fromDb(Map<String, Object?> row) {
    return ProgressModel(
      id: row['id'] as String,
      lessonId: row['lesson_id'] as String,
      positionSeconds: (row['position_seconds'] as int?) ?? 0,
      status: row['status'] as String,
      rev: (row['rev'] as int?) ?? 0,
      clientUpdatedAt:
          DateTime.tryParse((row['client_updated_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((row['updated_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class EnrolledCourseSummary {
  const EnrolledCourseSummary({
    required this.course,
    required this.totalLessons,
    required this.completedLessons,
    required this.percent,
    this.nextLesson,
    this.lastUpdatedAt,
  });

  final CourseModel course;
  final int totalLessons;
  final int completedLessons;
  final int percent;
  final LessonModel? nextLesson;
  final DateTime? lastUpdatedAt;

  bool get isCompleted => totalLessons > 0 && completedLessons >= totalLessons;
}

class ReviewModel {
  const ReviewModel({
    required this.id,
    required this.courseId,
    required this.userId,
    required this.userName,
    required this.rating,
    required this.comment,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String courseId;
  final String userId;
  final String userName;
  final int rating;
  final String comment;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ReviewModel.fromJson(Map<String, dynamic> json) {
    return ReviewModel(
      id: (json['id'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      userName: (json['userName'] ?? 'Student').toString(),
      rating: (json['rating'] as num?)?.toInt() ?? 0,
      comment: (json['comment'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class CourseFilter {
  const CourseFilter({
    this.query = '',
    this.category,
    this.level,
    this.sort = 'popular',
  });

  final String query;
  final String? category;
  final String? level;
  final String sort;

  bool get hasActiveFilters =>
      (category != null && category!.isNotEmpty) ||
      (level != null && level!.isNotEmpty) ||
      sort != 'popular';

  CourseFilter copyWith({
    String? query,
    String? category,
    String? level,
    String? sort,
    bool clearCategory = false,
    bool clearLevel = false,
  }) {
    return CourseFilter(
      query: query ?? this.query,
      category: clearCategory ? null : (category ?? this.category),
      level: clearLevel ? null : (level ?? this.level),
      sort: sort ?? this.sort,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CourseFilter &&
        other.query == query &&
        other.category == category &&
        other.level == level &&
        other.sort == sort;
  }

  @override
  int get hashCode => Object.hash(query, category, level, sort);
}
