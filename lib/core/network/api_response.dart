class PageMeta {
  const PageMeta({
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
    required this.hasNext,
    required this.hasPrev,
  });

  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final bool hasNext;
  final bool hasPrev;

  factory PageMeta.fromJson(Map<String, dynamic> json) {
    return PageMeta(
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      total: (json['total'] as num?)?.toInt() ?? 0,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 1,
      hasNext: json['hasNext'] == true,
      hasPrev: json['hasPrev'] == true,
    );
  }
}

class CursorMeta {
  const CursorMeta({
    required this.nextCursor,
    required this.hasMore,
  });

  final int? nextCursor;
  final bool hasMore;

  factory CursorMeta.fromJson(Map<String, dynamic> json) {
    return CursorMeta(
      nextCursor: (json['nextCursor'] as num?)?.toInt(),
      hasMore: json['hasMore'] == true,
    );
  }
}

class PaginatedData<T> {
  const PaginatedData({required this.items, required this.meta});

  final List<T> items;
  final PageMeta meta;
}

class CursorData<T> {
  const CursorData({required this.items, required this.meta});

  final List<T> items;
  final CursorMeta meta;
}
